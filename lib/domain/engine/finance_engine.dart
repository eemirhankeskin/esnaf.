import 'dart:math' as math;

import '../content/content_models.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../finance/ledger.dart';
import 'message_sink.dart';

/// Kredi taksitleri, gecikme ücretleri, mevduat faizi ve vade dönüşleri.
abstract final class FinanceEngine {
  static void run({
    required GameState state,
    required GameContent content,
    required int targetDay,
    required LedgerWriter ledger,
  }) {
    final b = content.balance;
    _processDeposits(state, content, targetDay, ledger);
    _processLoans(state, content, targetDay, ledger, b);
  }

  static void _processDeposits(
    GameState state,
    GameContent content,
    int targetDay,
    LedgerWriter ledger,
  ) {
    final matured = <String>[];
    for (final d in state.finance.deposits) {
      final daily = LedgerMath.depositDailyInterest(d.principalKurus, d.annualRateBps);
      if (daily > 0) {
        d.accruedInterestKurus += daily;
        ledger.post('deposit_interest', '${content.bankName(d.bankId)} mevduat faiz tahakkuku', (tx) {
          tx.debit(Accounts.interestReceivable, daily);
          tx.credit(Accounts.interestIncome, daily);
        }, relatedId: d.id);
      }
      if (targetDay >= d.maturityDay) {
        final payout = d.principalKurus + d.accruedInterestKurus;
        ledger.post('deposit_maturity', '${content.bankName(d.bankId)} vadeli mevduat dönüşü', (tx) {
          tx.debit(Accounts.cash, payout);
          tx.credit(Accounts.deposits, d.principalKurus);
          tx.credit(Accounts.interestReceivable, d.accruedInterestKurus);
        }, relatedId: d.id);
        matured.add(d.id);
        pushMessage(
          state,
          maxInbox: content.balance.maxInbox,
          day: targetDay,
          category: 'finans',
          severity: 'success',
          title: 'Mevduatınız vadesi doldu',
          body: '${content.bankName(d.bankId)} mevduatının anaparası ve faizi kasaya aktarıldı.',
          target: 'finance',
        );
      }
    }
    state.finance.deposits.removeWhere((d) => matured.contains(d.id));
  }

  static void _processLoans(
    GameState state,
    GameContent content,
    int targetDay,
    LedgerWriter ledger,
    BalanceConfig b,
  ) {
    final closed = <String>[];
    for (final loan in state.finance.loans) {
      // Vadesi geçen taksit için günlük gecikme ücreti tahakkuk eder.
      if (targetDay > loan.nextDueDay) {
        final penalty = LedgerMath.latePenalty(loan.installmentKurus, b.latePenaltyAnnualBps);
        loan.overduePenaltyKurus += penalty;
        ledger.post('late_fee', '${content.bankName(loan.bankId)} kredi gecikme ücreti', (tx) {
          tx.debit(Accounts.fees, penalty);
          tx.credit(Accounts.lateFees, penalty);
        }, relatedId: loan.id);
      }

      if (targetDay < loan.nextDueDay) continue;

      final interest = LedgerMath.monthlyInterest(loan.outstandingPrincipalKurus, loan.annualRateBps);
      final regularPrincipal = math.min(
        loan.outstandingPrincipalKurus,
        math.max(0, loan.installmentKurus - interest),
      );
      final principalPart = loan.remainingInstallments <= 1 ? loan.outstandingPrincipalKurus : regularPrincipal;
      final totalDue = principalPart + interest + loan.overduePenaltyKurus;

      if (!ledger.canAfford(totalDue)) {
        if (!loan.wasLate) {
          loan.wasLate = true;
          loan.lateCount++;
          state.finance.creditScore =
              (state.finance.creditScore - 8).clamp(b.creditScoreMin, b.creditScoreMax);
          pushMessage(
            state,
            maxInbox: b.maxInbox,
            day: targetDay,
            category: 'finans',
            severity: 'warning',
            title: 'Kredi taksiti ödenemedi',
            body: '${content.bankName(loan.bankId)} taksidi için kasada yeterli nakit yok. Gecikme ücreti işliyor.',
            target: 'finance',
          );
        }
        continue;
      }

      ledger.post('loan_payment', '${content.bankName(loan.bankId)} kredi taksiti', (tx) {
        tx.debit(Accounts.loanPrincipal, principalPart);
        tx.debit(Accounts.interest, interest);
        tx.debit(Accounts.lateFees, loan.overduePenaltyKurus);
        tx.credit(Accounts.cash, totalDue);
      }, relatedId: loan.id);

      loan.outstandingPrincipalKurus -= principalPart;
      loan.remainingInstallments -= 1;
      loan.overduePenaltyKurus = 0;
      final wasLate = loan.wasLate;
      loan.wasLate = false;
      loan.nextDueDay = targetDay + content.balance.monthlyDays;
      state.finance.creditScore = (state.finance.creditScore + (wasLate ? 0 : 2))
          .clamp(b.creditScoreMin, b.creditScoreMax);

      if (loan.remainingInstallments <= 0 || loan.outstandingPrincipalKurus <= 0) {
        closed.add(loan.id);
        pushMessage(
          state,
          maxInbox: b.maxInbox,
          day: targetDay,
          category: 'finans',
          severity: 'success',
          title: 'Kredi tamamen kapandı',
          body: '${content.bankName(loan.bankId)} kredisinin son taksiti ödendi.',
          target: 'finance',
        );
      }
    }
    state.finance.loans.removeWhere((l) => closed.contains(l.id));
  }
}
