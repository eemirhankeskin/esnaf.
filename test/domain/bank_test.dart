import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/core/game_exception.dart';
import 'package:is_simulasyonu/domain/commands/bank_commands.dart';
import 'package:is_simulasyonu/domain/content/content_models.dart';
import 'package:is_simulasyonu/domain/entities/finance.dart';
import 'package:is_simulasyonu/domain/finance/ledger.dart';

import '../test_helpers.dart';

void main() {
  late GameContent content;
  setUpAll(() => content = loadTestContent());

  group('Kredi', () {
    test('limit, taksit planı ve kullanım muhasebesi', () {
      final start = newTestGame(content);
      expect(LedgerMath.availableLoanLimit(start, content), 7100000);
      final installment = LedgerMath.monthlyInstallment(3000000, 4800, 12);
      expect(installment, greaterThan(3000000 ~/ 12));
      expect(installment * 12, greaterThan(3000000));

      final out = BankCommands.takeLoan(
        base: start,
        content: content,
        bankId: 'bank_guven',
        amountKurus: 3000000,
        termMonths: 12,
      );
      expect(out.state.finance.loans.length, 1);
      final loan = out.state.finance.loans.single;
      expect(loan.installmentKurus, installment);
      expect(loan.nextDueDay, 30);
      expect(loan.remainingInstallments, 12);
      expect(LedgerMath.cash(out.state), 18000000);
      expect(LedgerMath.loanPrincipal(out.state), 3000000);
      expect(LedgerMath.netAssets(out.state), 15000000);
      expect(LedgerMath.availableLoanLimit(out.state, content), 4100000);
      LedgerMath.assertBalanced(out.state);

      expect(
        () => BankCommands.takeLoan(base: start, content: content, bankId: 'bank_guven', amountKurus: 7200000, termMonths: 12),
        throwsA(isA<GameException>()),
      );
      expect(
        () => BankCommands.takeLoan(base: start, content: content, bankId: 'bank_guven', amountKurus: 3000000, termMonths: 9),
        throwsA(isA<GameException>()),
      );
      expect(
        () => BankCommands.takeLoan(base: start, content: content, bankId: 'bank_guven', amountKurus: 3000001, termMonths: 12),
        throwsA(isA<GameException>()),
      );
    });

    test('ilk taksit 30. günde ödenir; anapara, kalan taksit ve kredi notu güncellenir', () {
      final start = stockedTestGame(content);
      final borrowed = BankCommands.takeLoan(
        base: start,
        content: content,
        bankId: 'bank_guven',
        amountKurus: 3000000,
        termMonths: 12,
      ).state;
      final after29 = runDays(content, borrowed, 29).state;
      expect(after29.finance.loans.single.remainingInstallments, 12);
      expect(after29.finance.loans.single.nextDueDay, 30);

      final after30 = runDays(content, borrowed, 30).state;
      final loan = after30.finance.loans.single;
      expect(loan.remainingInstallments, 11);
      expect(loan.outstandingPrincipalKurus, lessThan(3000000));
      expect(loan.nextDueDay, 60);
      expect(after30.finance.creditScore, 652);
      expect(after30.reports.last.interestExpenseKurus, greaterThan(0));
      expect(after30.reports.last.cashEndKurus, lessThan(after29.reports.last.cashEndKurus + 500000));
      expect(after30.reports.fold<int>(0, (a, r) => a + r.netProfitKurus), LedgerMath.cumulativeProfit(after30));
      LedgerMath.assertBalanced(after30);
    });

    test('nakit yetmezse taksit gecikmeye düşer, ücret işler ve kredi notu geriler', () {
      final start = newTestGame(content);
      final borrowed = BankCommands.takeLoan(
        base: start,
        content: content,
        bankId: 'bank_guven',
        amountKurus: 5000000,
        termMonths: 6,
      ).state;
      // Kasadaki nakdi mevduata bağlayarak taksit ödeme gücünü geçici olarak sıfırla.
      final cash = LedgerMath.cash(borrowed);
      final locked = BankCommands.openDeposit(
        base: borrowed,
        content: content,
        bankId: 'bank_halk',
        amountKurus: (cash ~/ 100000) * 100000,
        termDays: 180,
      ).state;
      expect(LedgerMath.cash(locked), lessThan(500000));

      final late = runDays(content, locked, 31).state;
      final loan = late.finance.loans.single;
      expect(loan.wasLate, isTrue);
      expect(loan.lateCount, 1);
      expect(loan.remainingInstallments, 6);
      expect(loan.overduePenaltyKurus, greaterThan(0));
      expect(late.finance.creditScore, lessThan(650));
      expect(late.inbox.any((m) => m.title == 'Kredi taksiti ödenemedi'), isTrue);
      expect(late.reports.last.feeExpenseKurus, greaterThan(0));
      expect(late.reports.fold<int>(0, (a, r) => a + r.netProfitKurus), LedgerMath.cumulativeProfit(late));
      LedgerMath.assertBalanced(late);
    });

    test('erken kapatma kalan anapara ve gecikme ücretini öder', () {
      final start = stockedTestGame(content);
      final borrowed = BankCommands.takeLoan(
        base: start,
        content: content,
        bankId: 'bank_halk',
        amountKurus: 2000000,
        termMonths: 12,
      ).state;
      final loan = borrowed.finance.loans.single;
      final before = LedgerMath.cash(borrowed);
      final closed = BankCommands.repayLoan(base: borrowed, content: content, loanId: loan.id).state;
      expect(closed.finance.loans, isEmpty);
      expect(LedgerMath.loanPrincipal(closed), 0);
      expect(LedgerMath.cash(closed), before - loan.totalOutstandingKurus);
      expect(closed.finance.creditScore, 653);
      expect(closed.reports.fold<int>(0, (a, r) => a + r.netProfitKurus), LedgerMath.cumulativeProfit(closed));
      LedgerMath.assertBalanced(closed);
    });
  });

  group('Mevduat', () {
    test('günlük faiz tahakkuk eder, vade sonunda anapara ve faiz kasaya döner', () {
      final start = newTestGame(content);
      final daily = LedgerMath.depositDailyInterest(5000000, 3800);
      expect(daily, greaterThan(0));
      final out = BankCommands.openDeposit(
        base: start,
        content: content,
        bankId: 'bank_guven',
        amountKurus: 5000000,
        termDays: 30,
      );
      expect(out.state.finance.deposits.single.maturityDay, 30);
      expect(LedgerMath.cash(out.state), 10000000);

      final after10 = runDays(content, out.state, 10).state;
      expect(after10.finance.deposits.single.accruedInterestKurus, daily * 10);
      expect(after10.finance.balance(Accounts.interestReceivable), daily * 10);
      expect(LedgerMath.cash(after10), lessThan(10000000));

      final after30 = runDays(content, out.state, 30).state;
      expect(after30.finance.deposits, isEmpty);
      expect(after30.finance.balance(Accounts.interestReceivable), 0);
      expect(after30.finance.balance(Accounts.deposits), 0);
      expect(after30.reports.fold<int>(0, (a, r) => a + r.interestIncomeKurus), daily * 30);
      expect(after30.inbox.any((m) => m.title == 'Mevduatınız vadesi doldu'), isTrue);
      expect(after30.reports.fold<int>(0, (a, r) => a + r.netProfitKurus), LedgerMath.cumulativeProfit(after30));
      LedgerMath.assertBalanced(after30);
    });

    test('erken bozdurma anaparayı döndürür, tahakkuk etmiş faizi geri alır', () {
      final start = newTestGame(content);
      final opened = BankCommands.openDeposit(
        base: start,
        content: content,
        bankId: 'bank_guven',
        amountKurus: 5000000,
        termDays: 90,
      ).state;
      final after10 = runDays(content, opened, 10).state;
      final deposit = after10.finance.deposits.single;
      final accrued = deposit.accruedInterestKurus;
      expect(accrued, greaterThan(0));
      final profitBefore = LedgerMath.cumulativeProfit(after10);
      final cashBefore = LedgerMath.cash(after10);

      final withdrawn = BankCommands.withdrawDeposit(base: after10, content: content, depositId: deposit.id).state;
      expect(withdrawn.finance.deposits, isEmpty);
      expect(LedgerMath.cash(withdrawn), cashBefore + 5000000);
      expect(withdrawn.finance.balance(Accounts.interestReceivable), 0);
      expect(withdrawn.finance.balance(Accounts.interestIncome), 0);
      expect(LedgerMath.cumulativeProfit(withdrawn), profitBefore - accrued);
      LedgerMath.assertBalanced(withdrawn);

      // Geri alınan faiz bir sonraki günlük rapora yansır.
      final next = runDays(content, withdrawn, 1).state;
      expect(next.reports.fold<int>(0, (a, r) => a + r.netProfitKurus), LedgerMath.cumulativeProfit(next));
    });

    test('mevduat doğrulamaları', () {
      final start = newTestGame(content);
      expect(
        () => BankCommands.openDeposit(base: start, content: content, bankId: 'bank_guven', amountKurus: 100000, termDays: 30),
        throwsA(isA<GameException>()),
      );
      expect(
        () => BankCommands.openDeposit(base: start, content: content, bankId: 'bank_guven', amountKurus: 500000, termDays: 45),
        throwsA(isA<GameException>()),
      );
      expect(
        () => BankCommands.openDeposit(base: start, content: content, bankId: 'bank_guven', amountKurus: 500001, termDays: 30),
        throwsA(isA<GameException>()),
      );
      final poor = start.deepCopy();
      poor.finance.accounts[Accounts.cash] = 100000;
      expect(
        () => BankCommands.openDeposit(base: poor, content: content, bankId: 'bank_guven', amountKurus: 500000, termDays: 30),
        throwsA(isA<GameException>()),
      );
    });
  });
}
