import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/core/game_exception.dart';
import 'package:is_simulasyonu/domain/commands/bank_commands.dart';
import 'package:is_simulasyonu/domain/commands/market_commands.dart';
import 'package:is_simulasyonu/domain/content/content_models.dart';
import 'package:is_simulasyonu/domain/entities/finance.dart';
import 'package:is_simulasyonu/domain/finance/bank_math.dart';
import 'package:is_simulasyonu/domain/finance/banking_ops.dart';
import 'package:is_simulasyonu/domain/finance/ledger.dart';

import '../test_helpers.dart';

void main() {
  late GameContent content;
  setUpAll(() => content = loadTestContent());

  group('Kredi notu ve banka politikaları', () {
    test('0–1900 kredi notu dereceleri ve risk primleri', () {
      expect(BankMath.creditRatingLabel(0), 'Çok riskli');
      expect(BankMath.creditRatingLabel(499), 'Çok riskli');
      expect(BankMath.creditRatingLabel(500), 'Riskli');
      expect(BankMath.creditRatingLabel(799), 'Riskli');
      expect(BankMath.creditRatingLabel(800), 'Orta');
      expect(BankMath.creditRatingLabel(1099), 'Orta');
      expect(BankMath.creditRatingLabel(1100), 'İyi');
      expect(BankMath.creditRatingLabel(1299), 'İyi');
      expect(BankMath.creditRatingLabel(1300), 'Çok iyi');
      expect(BankMath.creditRatingLabel(1499), 'Çok iyi');
      expect(BankMath.creditRatingLabel(1500), 'Mükemmel');
      expect(BankMath.creditRatingLabel(1699), 'Mükemmel');
      expect(BankMath.creditRatingLabel(1700), 'Üst düzey');
      expect(BankMath.creditRatingLabel(1900), 'Üst düzey');
      expect(BankMath.riskPremiumBps(450), 1800);
      expect(BankMath.riskPremiumBps(1150), 250);
      expect(BankMath.riskPremiumBps(1350), 100);
      expect(BankMath.riskPremiumBps(1550), 0);
      expect(BankMath.riskPremiumBps(1750), -50);
    });

    test('üç bankanın limit, faiz ve değerlendirme farkları', () {
      final start = fundedTestGame(content);
      expect(start.finance.creditScore, 1150);
      final tarim = content.bank('bank_tarim');
      final netpara = content.bank('bank_netpara');
      final emek = content.bank('bank_emek');

      // 150.000 TL özkaynaklı işletmede kuruluş kredisi tabanı (150.000 TL) devrede.
      expect(LedgerMath.availableLoanLimit(start, content), 11700000);
      expect(BankMath.bankLoanLimit(start, content, tarim), 13400000);
      expect(BankMath.bankLoanLimit(start, content, netpara), 0, reason: 'NetPara yüksek kredi notu ister');
      expect(BankMath.bankLoanLimit(start, content, emek), 11700000);

      expect(BankMath.loanRateBps(start, content, tarim), 3550);
      expect(BankMath.loanRateBps(start, content, netpara), 3450);
      expect(BankMath.loanRateBps(start, content, emek), 3670);

      final a = BankMath.assessLoan(state: start, content: content, bank: tarim, amountKurus: 3000000, termMonths: 12);
      expect(a.approved, isTrue);
      expect(a.bankLimitKurus, 13400000);
      expect(a.annualRateBps, 3550);
      expect(a.riskPremiumBps, 250);
      expect(a.relationshipDiscountBps, 0);
      expect(a.installmentKurus, LedgerMath.monthlyInstallment(3000000, 3550, 12));
      expect(a.totalRepaymentKurus, a.installmentKurus * 12);

      final n = BankMath.assessLoan(state: start, content: content, bank: netpara, amountKurus: 1000000, termMonths: 12);
      expect(n.approved, isFalse);
      expect(n.rejectionReason, contains('1250'));

      // Büyük tutarlı kredide ek not şartı (Tarım: eşik üstü için en az 1100).
      final rich = start.deepCopy();
      rich.finance.accounts[Accounts.cash] = 50000000;
      rich.finance.accounts[Accounts.capital] = -50000000;
      rich.finance.creditScore = 1000;
      final big = BankMath.assessLoan(state: rich, content: content, bank: tarim, amountKurus: 16000000, termMonths: 12);
      expect(big.approved, isFalse);
      expect(big.rejectionReason, contains('1100'));
    });

    test('politika faizi, vade ve müşteri ilişkisi oranları değiştirir', () {
      final start = fundedTestGame(content);
      final tarim = content.bank('bank_tarim');
      final netpara = content.bank('bank_netpara');
      final emek = content.bank('bank_emek');

      // Mevduat: politika + banka marjı + vade primi.
      expect(BankMath.depositRateBps(start, content, tarim, 30), 3220);
      expect(BankMath.depositRateBps(start, content, netpara, 30), 3380);
      expect(BankMath.depositRateBps(start, content, emek, 30), 3120);
      expect(BankMath.depositRateBps(start, content, netpara, 7), 3280);
      expect(BankMath.depositRateBps(start, content, netpara, 365), 3640);

      final raised = start.deepCopy();
      raised.economy.policyRateBps += 500;
      expect(BankMath.loanRateBps(raised, content, tarim), 4050);
      expect(BankMath.depositRateBps(raised, content, netpara, 30), 3880);

      // İlişki seviyesi 5: Emek'te 60, NetPara'da 40 baz puan faiz indirimi.
      final loyal = start.deepCopy();
      BankingOps.relationship(loyal, 'bank_emek').points = 100;
      BankingOps.relationship(loyal, 'bank_netpara').points = 100;
      expect(BankMath.loanRateBps(loyal, content, emek), 3670 - 60);
      expect(BankMath.posCommissionBps(loyal, netpara), 150 - 25);
      expect(BankMath.posCommissionBps(start, tarim), 220);
      expect(BankMath.posCommissionBps(start, emek), 200);
    });
  });

  group('Kredi komutları ve muhasebe', () {
    test('Tarım Bankası kredisi onaylanır, vadesiz hesaba yatar ve muhasebeleşir', () {
      final start = fundedTestGame(content);
      final installment = LedgerMath.monthlyInstallment(3000000, 3550, 12);
      final out = BankCommands.takeLoan(
        base: start,
        content: content,
        bankId: 'bank_tarim',
        amountKurus: 3000000,
        termMonths: 12,
      );
      final s = out.state;
      expect(s.finance.loans.length, 1);
      final loan = s.finance.loans.single;
      expect(loan.installmentKurus, installment);
      expect(loan.annualRateBps, 3550);
      expect(loan.nextDueDay, 30);
      expect(loan.remainingInstallments, 12);
      expect(LedgerMath.cash(s), 18000000);
      expect(LedgerMath.freeCash(s), 15000000, reason: 'Kredi serbest nakde değil banka hesabına yatar');
      expect(s.banking.demandOf('bank_tarim'), 3000000);
      expect(LedgerMath.loanPrincipal(s), 3000000);
      expect(LedgerMath.netAssets(s), 15000000);
      expect(s.finance.creditScore, 1150);
      final rel = s.banking.relationships['bank_tarim']!;
      expect(rel.totalLoansTaken, 1);
      expect(rel.points, 8);
      expect(LedgerMath.availableLoanLimit(s, content), 8700000);
      expect(BankMath.bankLoanLimit(s, content, content.bank('bank_tarim')), 10000000);
      LedgerMath.assertBalanced(s);

      expect(
        () => BankCommands.takeLoan(base: start, content: content, bankId: 'bank_netpara', amountKurus: 1000000, termMonths: 12),
        throwsA(isA<GameException>()),
      );
      expect(
        () => BankCommands.takeLoan(base: start, content: content, bankId: 'bank_tarim', amountKurus: 500000, termMonths: 12),
        throwsA(isA<GameException>()),
      );
      expect(
        () => BankCommands.takeLoan(base: start, content: content, bankId: 'bank_tarim', amountKurus: 3000000, termMonths: 9),
        throwsA(isA<GameException>()),
      );
      expect(
        () => BankCommands.takeLoan(base: start, content: content, bankId: 'bank_tarim', amountKurus: 3000001, termMonths: 12),
        throwsA(isA<GameException>()),
      );
      expect(
        () => BankCommands.takeLoan(base: start, content: content, bankId: 'bank_yok', amountKurus: 3000000, termMonths: 12),
        throwsA(isA<GameException>()),
      );
    });

    test('ilk taksit 30. günde ödenir; anapara, kalan taksit, ilişki ve not güncellenir', () {
      final start = stockedTestGame(content);
      final borrowed = BankCommands.takeLoan(
        base: start,
        content: content,
        bankId: 'bank_tarim',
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
      expect(loan.wasLate, isFalse);
      final rel = after30.banking.relationships['bank_tarim']!;
      expect(rel.onTimePayments, 1);
      expect(rel.points, greaterThanOrEqualTo(12));
      expect(after30.finance.creditScore, inInclusiveRange(0, 1900));
      expect(after30.reports.last.interestExpenseKurus, greaterThan(0));
      expect(after30.reports.fold<int>(0, (a, r) => a + r.netProfitKurus), LedgerMath.cumulativeProfit(after30));
      LedgerMath.assertBalanced(after30);
    });

    test('likit yetmezse taksit gecikmeye düşer, gecikme ücreti işler, not ve ilişki geriler', () {
      final start = fundedTestGame(content);
      final borrowed = BankCommands.takeLoan(
        base: start,
        content: content,
        bankId: 'bank_tarim',
        amountKurus: 5000000,
        termMonths: 6,
      ).state;
      // Likidin büyük kısmını vadeli mevduata kilitle: günlük giderler ödenebilirken
      // 30. gündeki kredi taksitine yetecek likit kalmaz (yeni borç/iflas kuralları tetiklenmez).
      final cash = LedgerMath.cash(borrowed);
      final locked = BankCommands.openDeposit(
        base: borrowed,
        content: content,
        bankId: 'bank_tarim',
        amountKurus: ((cash - 4600000) ~/ 100000) * 100000,
        termDays: 180,
      ).state;
      expect(LedgerMath.freeCash(locked), lessThan(5000000));

      final late = runDays(content, locked, 31).state;
      final loan = late.finance.loans.single;
      expect(loan.wasLate, isTrue);
      expect(loan.lateCount, 1);
      expect(loan.remainingInstallments, 6);
      expect(loan.overduePenaltyKurus, greaterThan(0));
      expect(late.finance.creditScore, lessThan(1150 - 20));
      final rel = late.banking.relationships['bank_tarim']!;
      expect(rel.latePayments, 1);
      expect(late.inbox.any((m) => m.title == 'Kredi taksiti ödenemedi'), isTrue);
      expect(late.reports.last.feeExpenseKurus, greaterThan(0));
      expect(late.reports.fold<int>(0, (a, r) => a + r.netProfitKurus), LedgerMath.cumulativeProfit(late));
      LedgerMath.assertBalanced(late);
    });

    test('erken kapatma kalan borcu öder, notu ve ilişkiyi güçlendirir', () {
      final start = stockedTestGame(content);
      final borrowed = BankCommands.takeLoan(
        base: start,
        content: content,
        bankId: 'bank_emek',
        amountKurus: 2000000,
        termMonths: 12,
      ).state;
      final loan = borrowed.finance.loans.single;
      final before = LedgerMath.cash(borrowed);
      final scoreBefore = borrowed.finance.creditScore;
      final closed = BankCommands.repayLoan(base: borrowed, content: content, loanId: loan.id).state;
      expect(closed.finance.loans, isEmpty);
      expect(LedgerMath.loanPrincipal(closed), 0);
      expect(LedgerMath.cash(closed), before - loan.totalOutstandingKurus);
      expect(closed.finance.creditScore, (scoreBefore + 8).clamp(0, 1900));
      final rel = closed.banking.relationships['bank_emek']!;
      expect(rel.onTimePayments, 1);
      expect(rel.points, 14, reason: 'Kullanım +8, erken kapatma +6');
      expect(closed.reports.fold<int>(0, (a, r) => a + r.netProfitKurus), LedgerMath.cumulativeProfit(closed));
      LedgerMath.assertBalanced(closed);
    });

    test('sıfır sermayeli yeni işletme kuruluş kredisi çeker ve krediyle sipariş verebilir', () {
      final start = newTestGame(content);
      expect(LedgerMath.cash(start), 0);
      expect(start.finance.loans, isEmpty);
      final tarim = content.bank('bank_tarim');
      expect(LedgerMath.availableLoanLimit(start, content), 11700000);
      expect(BankMath.bankLoanLimit(start, content, tarim), 13400000);
      expect(BankMath.bankLoanLimit(start, content, content.bank('bank_emek')), 11700000);
      expect(BankMath.bankLoanLimit(start, content, content.bank('bank_netpara')), 0);

      final out = BankCommands.takeLoan(base: start, content: content, bankId: 'bank_tarim', amountKurus: 10000000, termMonths: 12);
      final s = out.state;
      expect(LedgerMath.cash(s), 10000000);
      expect(LedgerMath.freeCash(s), 0, reason: 'Kuruluş kredisi bankanın vadesiz hesabına yatar');
      expect(s.banking.demandOf('bank_tarim'), 10000000);
      expect(LedgerMath.netAssets(s), 0, reason: 'Kredi borcu özkaynak sayılmaz');
      expect(LedgerMath.loanPrincipal(s), 10000000);
      expect(LedgerMath.availableLoanLimit(s, content), 1700000);

      final ordered = MarketCommands.quickOrder(base: s, content: content).state;
      expect(ordered.orders, isNotEmpty);
      expect(LedgerMath.cash(ordered), lessThan(LedgerMath.cash(s)));
      expect(ordered.banking.demandOf('bank_tarim'), lessThan(10000000), reason: 'Sipariş ödemesi vadesiz hesaptan düşer');
      LedgerMath.assertBalanced(ordered);
    });
  });

  group('Mevduat', () {
    test('günlük faiz tahakkuk eder, vade sonunda anapara ve faiz banka hesabına döner', () {
      final start = fundedTestGame(content);
      final daily = LedgerMath.depositDailyInterest(5000000, 3220);
      expect(daily, greaterThan(0));
      final out = BankCommands.openDeposit(
        base: start,
        content: content,
        bankId: 'bank_tarim',
        amountKurus: 5000000,
        termDays: 30,
      );
      final dep = out.state.finance.deposits.single;
      expect(dep.annualRateBps, 3220);
      expect(dep.maturityDay, 30);
      expect(out.state.banking.hasAccount('bank_tarim'), isTrue);
      expect(LedgerMath.cash(out.state), 10000000);
      expect(out.state.banking.relationships['bank_tarim']!.depositOpenings, 1);

      final after10 = runDays(content, out.state, 10).state;
      expect(after10.finance.deposits.single.accruedInterestKurus, daily * 10);
      expect(after10.finance.balance(Accounts.interestReceivable), daily * 10);

      final after30 = runDays(content, out.state, 30).state;
      expect(after30.finance.deposits, isEmpty);
      expect(after30.finance.balance(Accounts.interestReceivable), 0);
      expect(after30.finance.balance(Accounts.deposits), 0);
      expect(after30.banking.demandOf('bank_tarim'), 5000000 + daily * 30);
      expect(after30.reports.fold<int>(0, (a, r) => a + r.interestIncomeKurus), daily * 30);
      expect(after30.inbox.any((m) => m.title == 'Mevduatınız vadesi doldu'), isTrue);
      expect(after30.reports.fold<int>(0, (a, r) => a + r.netProfitKurus), LedgerMath.cumulativeProfit(after30));
      LedgerMath.assertBalanced(after30);
    });

    test('erken bozdurma anaparayı banka hesabına döndürür, tahakkuk etmiş faizi geri alır', () {
      final start = fundedTestGame(content);
      final opened = BankCommands.openDeposit(
        base: start,
        content: content,
        bankId: 'bank_netpara',
        amountKurus: 5000000,
        termDays: 90,
      ).state;
      final after10 = runDays(content, opened, 10).state;
      final deposit = after10.finance.deposits.single;
      final accrued = deposit.accruedInterestKurus;
      expect(accrued, greaterThan(0));
      final profitBefore = LedgerMath.cumulativeProfit(after10);
      final cashBefore = LedgerMath.cash(after10);
      final freeBefore = LedgerMath.freeCash(after10);

      final withdrawn = BankCommands.withdrawDeposit(base: after10, content: content, depositId: deposit.id).state;
      expect(withdrawn.finance.deposits, isEmpty);
      expect(LedgerMath.cash(withdrawn), cashBefore + 5000000);
      expect(withdrawn.banking.demandOf('bank_netpara'), 5000000, reason: 'Anapara aynı bankanın vadesiz hesabına döner');
      expect(LedgerMath.freeCash(withdrawn), freeBefore, reason: 'Serbest nakit değişmez');
      expect(withdrawn.finance.balance(Accounts.interestReceivable), 0);
      expect(withdrawn.finance.balance(Accounts.interestIncome), 0);
      expect(LedgerMath.cumulativeProfit(withdrawn), profitBefore - accrued);
      LedgerMath.assertBalanced(withdrawn);

      final next = runDays(content, withdrawn, 1).state;
      expect(next.reports.fold<int>(0, (a, r) => a + r.netProfitKurus), LedgerMath.cumulativeProfit(next));
    });

    test('mevduat doğrulamaları ve vade aralığı', () {
      final start = fundedTestGame(content);
      expect(content.balance.depositTermsDays, [7, 30, 90, 180, 365]);
      expect(
        () => BankCommands.openDeposit(base: start, content: content, bankId: 'bank_tarim', amountKurus: 100000, termDays: 30),
        throwsA(isA<GameException>()),
      );
      expect(
        () => BankCommands.openDeposit(base: start, content: content, bankId: 'bank_tarim', amountKurus: 500000, termDays: 45),
        throwsA(isA<GameException>()),
      );
      expect(
        () => BankCommands.openDeposit(base: start, content: content, bankId: 'bank_tarim', amountKurus: 500001, termDays: 30),
        throwsA(isA<GameException>()),
      );
      expect(
        () => BankCommands.openDeposit(base: start, content: content, bankId: 'bank_yok', amountKurus: 500000, termDays: 30),
        throwsA(isA<GameException>()),
      );
      final poor = start.deepCopy();
      poor.finance.accounts[Accounts.cash] = 100000;
      expect(
        () => BankCommands.openDeposit(base: poor, content: content, bankId: 'bank_tarim', amountKurus: 500000, termDays: 30),
        throwsA(isA<GameException>()),
      );
      // 7 günlük kısa vade kabul edilir.
      final weekly = BankCommands.openDeposit(base: start, content: content, bankId: 'bank_tarim', amountKurus: 500000, termDays: 7);
      expect(weekly.state.finance.deposits.single.maturityDay, 7);
      expect(weekly.state.finance.deposits.single.annualRateBps, 3120, reason: '7 gün primi -100 baz puan');
    });
  });
}
