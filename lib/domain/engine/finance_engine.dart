import 'dart:math' as math;

import '../content/content_models.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../finance/bank_math.dart';
import '../finance/banking_ops.dart';
import '../../core/money.dart';
import '../finance/ledger.dart';
import '../phone/phone_ops.dart';
import '../social/npc_events.dart';
import 'message_sink.dart';

/// Kredi taksitleri, gecikme ücretleri, mevduat faizi, POS tahsilatları,
/// banka ücretleri ve kredi notunun günlük güncellemesi.
abstract final class FinanceEngine {
  static void run({
    required GameState state,
    required GameContent content,
    required int targetDay,
    required DateTime date,
    required LedgerWriter ledger,
  }) {
    final b = content.balance;
    _processDeposits(state, content, targetDay, ledger);
    _processPosSettlements(state, content, targetDay, ledger);
    _processLoans(state, content, targetDay, ledger, b);
    _processPosFee(state, content, targetDay, date, ledger, b);
    _updateDistress(state, content, targetDay, b);
    _driftCreditScore(state, content, b);
  }

  /// Özkaynak negatifken ödenmemiş borçla geçen günleri sayar; 10 günde iflas ettirir.
  static void _updateDistress(GameState state, GameContent content, int targetDay, BalanceConfig b) {
    if (state.finance.bankrupt) return;
    final insolvent = LedgerMath.netAssets(state) < 0 && state.finance.overduePayableDays > 0;
    if (!insolvent) {
      state.finance.distressDays = 0;
      return;
    }
    state.finance.distressDays += 1;
    final days = state.finance.distressDays;
    if (days == 3) {
      pushMessage(
        state,
        maxInbox: b.maxInbox,
        day: targetDay,
        category: 'finans',
        severity: 'warning',
        title: 'İflas riski',
        body: 'Üst üste 3 gündür özkaynağın negatif ve ödenmemiş borcun var. Borçlarını kapatmazsan işletme iflas edebilir.',
        target: 'finance',
      );
    } else if (days == 6) {
      pushMessage(
        state,
        maxInbox: b.maxInbox,
        day: targetDay,
        category: 'finans',
        severity: 'warning',
        title: 'İflas riski büyüyor',
        body: '6 gündür borçlarını ödeyemiyorsun ve özkaynağın negatifte. Kritik eşiğe yaklaştın; acil nakit sağlamalısın.',
        target: 'finance',
      );
    } else if (days >= 10) {
      state.finance.bankrupt = true;
      pushMessage(
        state,
        maxInbox: b.maxInbox,
        day: targetDay,
        category: 'finans',
        severity: 'danger',
        title: 'İşletme iflas etti',
        body: 'Üst üste 10 gün özkaynağın negatif kaldı ve borçlarını ödeyemedin. Bu kayıtta yeni gün ilerletilemez; Ayarlar’dan yeni bir oyun başlatabilirsin.',
        target: 'saves',
      );
    }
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
        // Vade dönüşü aynı bankanın vadesiz hesabına aktarılır.
        BankingOps.creditDemand(state, d.bankId, payout);
        matured.add(d.id);
        pushMessage(
          state,
          maxInbox: content.balance.maxInbox,
          day: targetDay,
          category: 'finans',
          severity: 'success',
          title: 'Mevduatınız vadesi doldu',
          body: '${content.bankName(d.bankId)} mevduatının anaparası ve faizi vadesiz hesabına aktarıldı.',
          target: 'finance',
        );
      }
    }
    state.finance.deposits.removeWhere((d) => matured.contains(d.id));
  }

  static void _processPosSettlements(
    GameState state,
    GameContent content,
    int targetDay,
    LedgerWriter ledger,
  ) {
    final settled = <String>[];
    for (final s in state.banking.pendingCardSettlements) {
      if (s.settlementDay > targetDay) continue;
      ledger.post('pos_settlement', '${content.bankName(s.bankId)} POS tahsilatı hesaba geçti', (tx) {
        tx.debit(Accounts.cash, s.netKurus);
        tx.credit(Accounts.posReceivable, s.netKurus);
      }, relatedId: s.bankId);
      BankingOps.creditDemand(state, s.bankId, s.netKurus);
      settled.add(s.id);
    }
    state.banking.pendingCardSettlements.removeWhere((s) => settled.contains(s.id));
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
      final hasBank = content.banksById.containsKey(loan.bankId);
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
              (state.finance.creditScore - 30).clamp(b.creditScoreMin, b.creditScoreMax);
          if (hasBank) {
            final rel = BankingOps.relationship(state, loan.bankId);
            rel.latePayments++;
            BankingOps.addPoints(state, loan.bankId, -8);
          }
          NpcEvents.loanLate(state: state, content: content, bankId: loan.bankId);
          PhoneOps.pushNotification(
            state,
            appId: loan.bankId,
            title: content.bankName(loan.bankId),
            body: '${formatMoney(loan.installmentKurus, whole: true)} kredi taksiti ödenemedi; gecikme ücreti işliyor.',
          );
          pushMessage(
            state,
            maxInbox: b.maxInbox,
            day: targetDay,
            category: 'finans',
            severity: 'warning',
            title: 'Kredi taksiti ödenemedi',
            body: '${content.bankName(loan.bankId)} taksidi için yeterli likit yok. Gecikme ücreti işliyor ve kredi notun düşüyor.',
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
      state.finance.creditScore = (state.finance.creditScore + (wasLate ? 0 : 4))
          .clamp(b.creditScoreMin, b.creditScoreMax);
      if (hasBank) {
        final rel = BankingOps.relationship(state, loan.bankId);
        if (wasLate) {
          BankingOps.addPoints(state, loan.bankId, 1);
        } else {
          rel.onTimePayments++;
          BankingOps.addPoints(state, loan.bankId, 4);
        }
      }
      NpcEvents.loanPaid(state: state, content: content, bankId: loan.bankId, onTime: !wasLate);
      PhoneOps.pushNotification(
        state,
        appId: loan.bankId,
        title: content.bankName(loan.bankId),
        body: '${formatMoney(totalDue, whole: true)} kredi taksiti ödendi. Kalan anapara ${formatMoney(loan.outstandingPrincipalKurus, whole: true)}.',
      );

      if (loan.remainingInstallments <= 0 || loan.outstandingPrincipalKurus <= 0) {
        closed.add(loan.id);
        if (hasBank) BankingOps.addPoints(state, loan.bankId, 2);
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

  static void _processPosFee(
    GameState state,
    GameContent content,
    int targetDay,
    DateTime date,
    LedgerWriter ledger,
    BalanceConfig b,
  ) {
    final bankId = state.banking.posBankId;
    if (bankId == null) return;
    final bank = content.banksById[bankId];
    if (bank == null) {
      state.banking.posBankId = null;
      state.banking.posNextFeeDay = 0;
      return;
    }
    if (targetDay < state.banking.posNextFeeDay) return;

    final fee = bank.posMonthlyFeeKurus;
    if (fee > 0 && !ledger.canAfford(fee)) {
      emitOnce(
        state,
        currentDay: targetDay,
        maxInbox: b.maxInbox,
        key: 'pos_fee_unpaid',
        cooldownDays: 3,
        category: 'finans',
        severity: 'warning',
        title: 'POS aylık ücreti ödenemedi',
        body: '${bank.name} POS kullanım ücreti için yeterli likit yok. Ücret tahsil edilene kadar tekrar denenecek.',
        target: 'finance',
      );
      return;
    }
    if (fee > 0) {
      ledger.post('pos_fee', '${bank.name} POS aylık kullanım ücreti', (tx) {
        tx.debit(Accounts.bankFees, fee);
        tx.credit(Accounts.cash, fee);
      }, relatedId: bankId);
    }
    state.banking.posNextFeeDay = _nextMonthFirstDayNumber(state, date);
  }

  static void _driftCreditScore(GameState state, GameContent content, BalanceConfig b) {
    final target = BankMath.creditScoreTarget(state, content);
    final current = state.finance.creditScore;
    if (current < target) {
      state.finance.creditScore = math.min(target, current + 1).clamp(b.creditScoreMin, b.creditScoreMax);
    } else if (current > target) {
      state.finance.creditScore = math.max(target, current - 1).clamp(b.creditScoreMin, b.creditScoreMax);
    }
  }

  static int _nextMonthFirstDayNumber(GameState state, DateTime date) {
    final nextMonthFirst = DateTime.utc(date.year, date.month + 1, 1);
    final start = DateTime.utc(state.startYear, state.startMonth, state.startDay);
    return nextMonthFirst.difference(start).inDays + 1;
  }
}
