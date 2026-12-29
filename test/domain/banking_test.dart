import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/core/game_exception.dart';
import 'package:is_simulasyonu/domain/commands/banking_commands.dart';
import 'package:is_simulasyonu/domain/content/content_models.dart';
import 'package:is_simulasyonu/domain/entities/finance.dart';
import 'package:is_simulasyonu/domain/finance/bank_math.dart';
import 'package:is_simulasyonu/domain/finance/ledger.dart';

import '../test_helpers.dart';

void main() {
  late GameContent content;
  setUpAll(() => content = loadTestContent());

  group('Vadesiz hesaplar', () {
    test('hesap açma, para yatırma ve çekme toplam nakdi değiştirmez', () {
      final start = fundedTestGame(content);
      final opened = BankingCommands.openDemandAccount(base: start, content: content, bankId: 'bank_tarim');
      expect(opened.state.banking.hasAccount('bank_tarim'), isTrue);
      expect(opened.state.banking.demandOf('bank_tarim'), 0);
      expect(opened.state.banking.relationships['bank_tarim']!.points, 5);
      expect(opened.journal, isEmpty);
      expect(
        () => BankingCommands.openDemandAccount(base: opened.state, content: content, bankId: 'bank_tarim'),
        throwsA(isA<GameException>()),
      );

      final deposited = BankingCommands.depositToDemand(base: opened.state, content: content, bankId: 'bank_tarim', amountKurus: 1000000);
      expect(deposited.state.banking.demandOf('bank_tarim'), 1000000);
      expect(LedgerMath.cash(deposited.state), 15000000);
      expect(LedgerMath.freeCash(deposited.state), 14000000);
      LedgerMath.assertBalanced(deposited.state);

      final withdrawn = BankingCommands.withdrawFromDemand(base: deposited.state, content: content, bankId: 'bank_tarim', amountKurus: 400000);
      expect(withdrawn.state.banking.demandOf('bank_tarim'), 600000);
      expect(LedgerMath.freeCash(withdrawn.state), 14400000);
      expect(LedgerMath.cash(withdrawn.state), 15000000);
      LedgerMath.assertBalanced(withdrawn.state);

      expect(
        () => BankingCommands.depositToDemand(base: deposited.state, content: content, bankId: 'bank_tarim', amountKurus: 15000000),
        throwsA(isA<GameException>()),
      );
      expect(
        () => BankingCommands.withdrawFromDemand(base: deposited.state, content: content, bankId: 'bank_tarim', amountKurus: 1000001),
        throwsA(isA<GameException>()),
      );
      expect(
        () => BankingCommands.depositToDemand(base: start, content: content, bankId: 'bank_tarim', amountKurus: 100000),
        throwsA(isA<GameException>()),
        reason: 'Hesap açılmadan para yatırılamaz',
      );
    });
  });

  group('Bankalar arası transfer', () {
    test('transfer toplam nakdi değiştirmez; yalnızca ücret gider yazılır', () {
      var s = BankingCommands.openDemandAccount(base: fundedTestGame(content), content: content, bankId: 'bank_tarim').state;
      s = BankingCommands.openDemandAccount(base: s, content: content, bankId: 'bank_netpara').state;
      s = BankingCommands.depositToDemand(base: s, content: content, bankId: 'bank_tarim', amountKurus: 2000000).state;
      final cashBefore = LedgerMath.cash(s); // 15.000.000
      final freeBefore = LedgerMath.freeCash(s); // 13.000.000
      final fee = content.bank('bank_tarim').transferFeeKurus;
      expect(fee, 500);

      final out = BankingCommands.transferBetweenBanks(base: s, content: content, fromBankId: 'bank_tarim', toBankId: 'bank_netpara', amountKurus: 1000000);
      final t = out.state;
      expect(t.banking.demandOf('bank_tarim'), 2000000 - 1000000 - fee);
      expect(t.banking.demandOf('bank_netpara'), 1000000);
      expect(t.banking.totalDemand, 1999500);
      expect(LedgerMath.cash(t), cashBefore - fee);
      expect(LedgerMath.freeCash(t), freeBefore, reason: 'Ücret kaynak banka hesabından düşer, serbest nakit değişmez');
      expect(t.finance.balance(Accounts.bankFees), fee);
      expect(out.journal, hasLength(1));
      expect(out.journal.single.type, 'bank_transfer_fee');
      expect(out.journal.single.cashDeltaKurus, -fee);
      expect(t.banking.relationships['bank_tarim']!.transfers, 1);
      expect(t.banking.relationships['bank_netpara']!.transfers, 1);
      expect(t.banking.relationships['bank_tarim']!.points, 6, reason: 'Hesap açma +5, transfer +1');
      expect(t.banking.relationships['bank_netpara']!.points, 6);
      LedgerMath.assertBalanced(t);

      expect(
        () => BankingCommands.transferBetweenBanks(base: s, content: content, fromBankId: 'bank_tarim', toBankId: 'bank_netpara', amountKurus: 2000000),
        throwsA(isA<GameException>()),
        reason: 'Tutar + ücret kaynak bakiyeyi aşar',
      );
      expect(
        () => BankingCommands.transferBetweenBanks(base: s, content: content, fromBankId: 'bank_tarim', toBankId: 'bank_tarim', amountKurus: 100000),
        throwsA(isA<GameException>()),
      );
      expect(
        () => BankingCommands.transferBetweenBanks(base: s, content: content, fromBankId: 'bank_tarim', toBankId: 'bank_emek', amountKurus: 100000),
        throwsA(isA<GameException>()),
        reason: 'Hedef bankada hesap yok',
      );
    });

    test('NetPara transfer ücreti 100 kuruş, Emek 700 kuruştur', () {
      var s = BankingCommands.openDemandAccount(base: fundedTestGame(content), content: content, bankId: 'bank_netpara').state;
      s = BankingCommands.openDemandAccount(base: s, content: content, bankId: 'bank_emek').state;
      s = BankingCommands.depositToDemand(base: s, content: content, bankId: 'bank_netpara', amountKurus: 1000000).state;
      final out = BankingCommands.transferBetweenBanks(base: s, content: content, fromBankId: 'bank_netpara', toBankId: 'bank_emek', amountKurus: 500000);
      expect(out.state.banking.demandOf('bank_netpara'), 1000000 - 500000 - 100);
      expect(out.state.finance.balance(Accounts.bankFees), 100);
      LedgerMath.assertBalanced(out.state);
    });
  });

  group('POS sistemi', () {
    test('POS başvurusu hesabı otomatik açar ve komisyon/settlement politikasını belirler', () {
      final start = fundedTestGame(content);
      final out = BankingCommands.applyPos(base: start, content: content, bankId: 'bank_netpara');
      expect(out.state.banking.posBankId, 'bank_netpara');
      expect(out.state.banking.hasAccount('bank_netpara'), isTrue);
      expect(out.state.banking.posNextFeeDay, 32, reason: 'Sonraki ayın 1’i');
      final rel = out.state.banking.relationships['bank_netpara']!;
      expect(rel.posApplications, 1);
      expect(rel.points, 4);
      expect(
        () => BankingCommands.applyPos(base: out.state, content: content, bankId: 'bank_netpara'),
        throwsA(isA<GameException>()),
      );
    });

    test('NetPara POS aynı gün tahsil eder; komisyon ayrı gider yazılır', () {
      final base = stockedTestGame(content, seed: 42);
      final posState = BankingCommands.applyPos(base: base, content: content, bankId: 'bank_netpara').state;
      final withPos = runDays(content, posState, 1).state;
      final withoutPos = runDays(content, base, 1).state;

      expect(withPos.reports.single.revenueKurus, greaterThan(withoutPos.reports.single.revenueKurus));
      expect(withPos.finance.balance(Accounts.posCommission), greaterThan(0));
      expect(withPos.finance.balance(Accounts.posReceivable), 0, reason: 'NetPara aynı gün tahsil eder');
      expect(withPos.banking.pendingCardSettlements, isEmpty);
      expect(withPos.banking.demandOf('bank_netpara'), greaterThan(0));
      expect(withPos.reports.single.otherExpenseKurus, withPos.finance.balance(Accounts.posCommission) + withPos.finance.balance(Accounts.bankFees) + withPos.finance.balance(Accounts.other));
      expect(withPos.reports.fold<int>(0, (a, r) => a + r.netProfitKurus), LedgerMath.cumulativeProfit(withPos));
      expect(withPos.finance.recentTransactions.any((t) => t.type == 'pos_sale'), isTrue);
      expect(withPos.finance.recentTransactions.any((t) => t.type == 'pos_settlement'), isTrue);
      LedgerMath.assertBalanced(withPos);
    });

    test('Tarım POS tahsilatı 2 gün sonra hesaba geçer ve alacak kaydı korunur', () {
      final base = stockedTestGame(content, seed: 42);
      final posState = BankingCommands.applyPos(base: base, content: content, bankId: 'bank_tarim').state;
      expect(posState.banking.relationships['bank_tarim']!.points, 4);
      final day1 = runDays(content, posState, 1).state;
      expect(day1.banking.pendingCardSettlements, isNotEmpty);
      expect(day1.finance.balance(Accounts.posReceivable), day1.banking.pendingPosNetKurus);
      expect(day1.finance.balance(Accounts.posReceivable), greaterThan(0));
      expect(day1.banking.demandOf('bank_tarim'), 0, reason: 'Tahsilat henüz hesaba geçmedi');
      expect(day1.finance.balance(Accounts.posCommission), greaterThan(0));
      LedgerMath.assertBalanced(day1);

      final after3 = runDays(content, posState, 3).state;
      expect(after3.finance.balance(Accounts.posReceivable), after3.banking.pendingPosNetKurus);
      expect(after3.banking.demandOf('bank_tarim'), greaterThan(0), reason: '1. günün tahsilatı 3. günde hesaba geçer');
      expect(after3.finance.recentTransactions.any((t) => t.type == 'pos_settlement'), isTrue);
      expect(after3.reports.fold<int>(0, (a, r) => a + r.netProfitKurus), LedgerMath.cumulativeProfit(after3));
      LedgerMath.assertBalanced(after3);
    });
  });

  group('Kredi notu hedefi', () {
    test('faaliyet süresi ve kârlılık hedefi yükseltir, borçluluk düşürür', () {
      final start = fundedTestGame(content);
      final baseTarget = BankMath.creditScoreTarget(start, content);

      final aged = start.deepCopy();
      aged.day = 200;
      expect(BankMath.creditScoreTarget(aged, content), greaterThan(baseTarget));

      final indebted = start.deepCopy();
      indebted.finance.accounts[Accounts.loanPrincipal] = -10000000;
      indebted.finance.accounts[Accounts.cash] = (indebted.finance.accounts[Accounts.cash] ?? 0) + 10000000;
      expect(BankMath.creditScoreTarget(indebted, content), lessThan(baseTarget));

      final profitable = runDays(content, stockedTestGame(content), 1).state;
      expect(BankMath.creditScoreTarget(profitable, content), greaterThan(baseTarget));
    });
  });
}
