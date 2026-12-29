import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/core/game_exception.dart';
import 'package:is_simulasyonu/domain/commands/bank_commands.dart';
import 'package:is_simulasyonu/domain/commands/contract_commands.dart';
import 'package:is_simulasyonu/domain/content/content_models.dart';
import 'package:is_simulasyonu/domain/engine/contract_engine.dart';
import 'package:is_simulasyonu/domain/engine/daily_simulation.dart';
import 'package:is_simulasyonu/domain/engine/market_math.dart';
import 'package:is_simulasyonu/domain/entities/finance.dart';
import 'package:is_simulasyonu/domain/finance/ledger.dart';
import 'package:is_simulasyonu/domain/realestate/contract_math.dart';

import '../test_helpers.dart';

void main() {
  late GameContent content;
  setUpAll(() => content = loadTestContent());

  test('mülk ilanları, konumlar ve devralınan kira sözleşmesi yüklenir', () {
    expect(content.properties.map((p) => p.id), containsAll(['prop_merkez', 'prop_cadde', 'prop_semt', 'prop_avm']));
    expect(content.location('loc_cadde').baseTraffic, 330);
    expect(content.location('loc_semt').baseTraffic, 170);
    final game = newTestGame(content);
    final lease = game.contracts.activeLease;
    expect(lease, isNotNull);
    expect(lease!.propertyId, 'prop_merkez');
    expect(lease.monthlyRentKurus, 3000000);
    expect(lease.depositKurus, 0);
    expect(lease.earlyTerminationPenaltyMonths, 1);
    expect(lease.maintenanceResponsible, 'malik');
    expect(game.store.propertyId, 'prop_merkez');
    expect(game.store.owned, isFalse);
    expect(MarketMath.monthlyRent(game, content), 3000000, reason: 'Başlangıç kirası eski piyasa kirasıyla aynı');
  });

  test('pazarlık kuralları: tavizler kabul sınırını düşürür, düşük teklif reddedilir', () {
    final cadde = content.property('prop_cadde');
    final base = ContractMath.assessLease(
      property: cadde,
      offeredRentKurus: 4656000,
      termMonths: 12,
      annualIncreaseBps: 2000,
      depositMonths: 2,
      maintenanceResponsible: 'kiraci',
      earlyTerminationPenaltyMonths: 2,
    );
    expect(base.concessionBps, 300);
    expect(base.minAcceptableRentKurus, 4656000);
    expect(base.approved, isTrue);

    final low = ContractMath.assessLease(
      property: cadde,
      offeredRentKurus: 4600000,
      termMonths: 12,
      annualIncreaseBps: 2000,
      depositMonths: 2,
      maintenanceResponsible: 'kiraci',
      earlyTerminationPenaltyMonths: 2,
    );
    expect(low.approved, isFalse);
    expect(low.reason, contains('en az'));

    final generous = ContractMath.assessLease(
      property: cadde,
      offeredRentKurus: 4320000,
      termMonths: 24,
      annualIncreaseBps: 3000,
      depositMonths: 3,
      maintenanceResponsible: 'kiraci',
      earlyTerminationPenaltyMonths: 3,
    );
    expect(generous.concessionBps, 1000);
    expect(generous.minAcceptableRentKurus, 4320000);
    expect(generous.approved, isTrue);
  });

  test('kira sözleşmesi imzalanınca depozito ödenir, eski sözleşme kapatılır ve dükkân taşınır', () {
    final start = newTestGame(content);
    final borrowed = BankCommands.takeLoan(
      base: start,
      content: content,
      bankId: 'bank_tarim',
      amountKurus: 10000000,
      termMonths: 12,
    ).state;
    final out = ContractCommands.signLease(
      base: borrowed,
      content: content,
      propertyId: 'prop_semt',
      offeredRentKurus: 1950000,
      termMonths: 12,
      annualIncreaseBps: 2000,
      depositMonths: 1,
      maintenanceResponsible: 'kiraci',
      earlyTerminationPenaltyMonths: 2,
    );
    final s = out.state;
    expect(s.store.propertyId, 'prop_semt');
    expect(s.store.locationId, 'loc_semt');
    expect(s.store.capacityUnits, 800);
    expect(s.store.owned, isFalse);
    final lease = s.contracts.activeLease!;
    expect(lease.propertyId, 'prop_semt');
    expect(lease.monthlyRentKurus, 1950000);
    expect(lease.depositKurus, 1950000);
    expect(lease.termMonths, 12);
    expect(lease.endDay, 1 + 12 * 30);
    expect(lease.nextIncreaseDay, 1 + 365);
    expect(lease.clauses.map((c) => c.kind), containsAll(['parties', 'rent', 'term', 'increase', 'deposit', 'termination', 'maintenance']));
    expect(s.contracts.leases.where((c) => c.status == 'terminated').length, 1);
    expect(s.finance.accounts[Accounts.rentDeposit], 1950000);
    expect(s.finance.accounts[Accounts.contractPenalty], 3000000, reason: 'Eski sözleşme 1 aylık tazminat');
    expect(LedgerMath.cash(s), 10000000 - 1950000 - 3000000);
    expect(MarketMath.monthlyRent(s, content), 1950000);
    expect(s.contracts.contracts.length, 2);
    LedgerMath.assertBalanced(s);

    // Kısa süreli sözleşmede süre sonu uzar ve yıllık artış uygulanır.
    ContractEngine.run(
      state: s,
      content: content,
      targetDay: 361,
      ledger: LedgerWriter(s, txDay: 361, maxRecentTransactions: content.balance.maxRecentTransactions),
    );
    expect(s.contracts.activeLease!.endDay, 1 + 24 * 30);
    expect(s.inbox.any((m) => m.title == 'Kira sözleşmesi yenilendi'), isTrue);
    ContractEngine.run(
      state: s,
      content: content,
      targetDay: 366,
      ledger: LedgerWriter(s, txDay: 366, maxRecentTransactions: content.balance.maxRecentTransactions),
    );
    expect(s.contracts.activeLease!.monthlyRentKurus, 1950000 * 12000 ~/ 10000);
    expect(s.contracts.activeLease!.nextIncreaseDay, 366 + 365);
    expect(s.inbox.any((m) => m.title == 'Kira artışı uygulandı'), isTrue);
  });

  test('kapasite yetersizse veya nakit yetmezse taşınma engellenir', () {
    final start = newTestGame(content);
    final crowded = start.deepCopy();
    crowded.products['p_ekmek']!.stockUnits = 900;
    expect(
      () => ContractCommands.signLease(
        base: crowded,
        content: content,
        propertyId: 'prop_semt',
        offeredRentKurus: 1950000,
        termMonths: 12,
        annualIncreaseBps: 2000,
        depositMonths: 1,
        maintenanceResponsible: 'kiraci',
        earlyTerminationPenaltyMonths: 2,
      ),
      throwsA(isA<GameException>()),
    );
    // Sermaye yokken depozito ve tazminat ödenemez.
    expect(
      () => ContractCommands.signLease(
        base: start,
        content: content,
        propertyId: 'prop_semt',
        offeredRentKurus: 1950000,
        termMonths: 12,
        annualIncreaseBps: 2000,
        depositMonths: 1,
        maintenanceResponsible: 'kiraci',
        earlyTerminationPenaltyMonths: 2,
      ),
      throwsA(isA<GameException>()),
    );
    // Ev sahibinin kabul etmeyeceği düşük teklif reddedilir.
    final rich = start.deepCopy();
    rich.finance.accounts[Accounts.cash] = 50000000;
    rich.finance.accounts[Accounts.capital] = -50000000;
    expect(
      () => ContractCommands.signLease(
        base: rich,
        content: content,
        propertyId: 'prop_cadde',
        offeredRentKurus: 4000000,
        termMonths: 12,
        annualIncreaseBps: 2000,
        depositMonths: 2,
        maintenanceResponsible: 'kiraci',
        earlyTerminationPenaltyMonths: 2,
      ),
      throwsA(isA<GameException>()),
    );
  });

  test('dükkân satın alınınca kira yükümlülüğü biter ve gayrimenkul varlığa yazılır', () {
    final rich = newTestGame(content).deepCopy();
    rich.finance.accounts[Accounts.cash] = 100000000;
    rich.finance.accounts[Accounts.capital] = -100000000;
    final out = ContractCommands.buyCurrentProperty(base: rich, content: content);
    final s = out.state;
    expect(s.store.owned, isTrue);
    expect(s.contracts.activeLease, isNull);
    expect(s.finance.accounts[Accounts.property], 90000000);
    expect(LedgerMath.cash(s), 10000000);
    expect(s.contracts.contracts.last.kind, 'satin_alma');
    expect(s.contracts.contracts.last.status, 'completed');
    expect(MarketMath.monthlyRent(s, content), 0);
    LedgerMath.assertBalanced(s);

    final next = DailySimulation.advance(base: s, content: content, newRevision: s.revision + 1).state;
    expect(next.reports.last.rentKurus, 0, reason: 'Kendi dükkânında kira gideri yok');
    expect(next.reports.last.netProfitKurus, LedgerMath.cumulativeProfit(next));
    LedgerMath.assertBalanced(next);

    expect(() => ContractCommands.buyCurrentProperty(base: newTestGame(content), content: content), throwsA(isA<GameException>()));
  });

  test('kiraci bakım sorumluluğu günlük bakım gideri doğurur', () {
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
    expect(MarketMath.dailyMaintenance(signed, 31), greaterThan(0));
    final next = DailySimulation.advance(base: signed, content: content, newRevision: signed.revision + 1);
    expect(next.journal.any((tx) => tx.type == 'maintenance_accrual'), isTrue);
    expect(next.state.reports.last.rentKurus, (MarketMath.monthlyRent(next.state, content) / 31).round());
    expect(next.state.reports.last.rentKurus, lessThan((3000000 / 31).round()), reason: 'Yeni kira eski dükkândan düşük');
    expect(next.state.reports.last.netProfitKurus, LedgerMath.cumulativeProfit(next.state));
    LedgerMath.assertBalanced(next.state);
  });
}
