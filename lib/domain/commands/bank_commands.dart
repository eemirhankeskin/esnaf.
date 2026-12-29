import '../../core/game_exception.dart';
import '../../core/money.dart';
import '../content/content_models.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../finance/ledger.dart';
import 'command_outcome.dart';

/// Kredi ve vadeli mevduat komutları.
abstract final class BankCommands {
  static CommandOutcome takeLoan({
    required GameState base,
    required GameContent content,
    required String bankId,
    required int amountKurus,
    required int termMonths,
  }) {
    final bank = content.banksById[bankId];
    if (bank == null) throw const GameException('Banka bulunamadı.');
    final b = content.balance;
    if (!b.loanTermsMonths.contains(termMonths)) {
      throw GameException('Vade ${b.loanTermsMonths.join(', ')} aydan biri olmalı.');
    }
    if (amountKurus < b.loanMinKurus) {
      throw GameException('En az ${formatMoney(b.loanMinKurus, whole: true)} kredi kullanabilirsin.');
    }
    if (amountKurus % b.loanStepKurus != 0) {
      throw GameException('Kredi tutarı ${formatMoney(b.loanStepKurus, whole: true)} katı olmalı.');
    }
    final limit = LedgerMath.availableLoanLimit(base, content);
    if (amountKurus > limit) {
      throw GameException('Kredi limitin yetersiz. Kullanılabilir limit: ${formatMoney(limit, whole: true)}.');
    }
    final installment = LedgerMath.monthlyInstallment(amountKurus, bank.loanRateBps, termMonths);
    if (installment <= 0) throw const GameException('Kredi planı hesaplanamadı.');

    final state = nextRevisionState(base);
    final ledger = LedgerWriter(state, txDay: state.currentDayNumber, maxRecentTransactions: b.maxRecentTransactions);
    final loan = Loan(
      id: state.allocateId('loan'),
      bankId: bankId,
      principalKurus: amountKurus,
      annualRateBps: bank.loanRateBps,
      termMonths: termMonths,
      installmentKurus: installment,
      outstandingPrincipalKurus: amountKurus,
      remainingInstallments: termMonths,
      nextDueDay: state.day + b.monthlyDays,
    );
    state.finance.loans.add(loan);
    ledger.post('loan_draw', '${bank.name} kredisi kullanıldı', (tx) {
      tx.debit(Accounts.cash, amountKurus);
      tx.credit(Accounts.loanPrincipal, amountKurus);
    }, relatedId: loan.id);
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: List.unmodifiable(ledger.journal),
      message: '${formatMoney(amountKurus, whole: true)} kredi hesabına aktarıldı. Aylık taksit: ${formatMoney(installment, whole: true)}.',
    );
  }

  static CommandOutcome repayLoan({
    required GameState base,
    required GameContent content,
    required String loanId,
  }) {
    final state = nextRevisionState(base);
    final loan = state.finance.loans.where((l) => l.id == loanId).firstOrNull;
    if (loan == null) throw const GameException('Kredi bulunamadı.');
    final b = content.balance;
    final total = loan.totalOutstandingKurus;
    final ledger = LedgerWriter(state, txDay: state.currentDayNumber, maxRecentTransactions: b.maxRecentTransactions);
    if (!ledger.canAfford(total)) {
      throw GameException('Krediyi kapatmak için yeterli nakit yok. Gereken: ${formatMoney(total, whole: true)}.');
    }
    final bankName = content.bankName(loan.bankId);
    ledger.post('loan_repay', '$bankName kredisi erken kapatıldı', (tx) {
      tx.debit(Accounts.loanPrincipal, loan.outstandingPrincipalKurus);
      tx.debit(Accounts.lateFees, loan.overduePenaltyKurus);
      tx.credit(Accounts.cash, total);
    }, relatedId: loan.id);
    state.finance.loans.removeWhere((l) => l.id == loanId);
    state.finance.creditScore = (state.finance.creditScore + 3).clamp(b.creditScoreMin, b.creditScoreMax);
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: List.unmodifiable(ledger.journal),
      message: 'Kredi tamamen kapatıldı (${formatMoney(total, whole: true)}).',
    );
  }

  static CommandOutcome openDeposit({
    required GameState base,
    required GameContent content,
    required String bankId,
    required int amountKurus,
    required int termDays,
  }) {
    final bank = content.banksById[bankId];
    if (bank == null) throw const GameException('Banka bulunamadı.');
    final b = content.balance;
    if (!b.depositTermsDays.contains(termDays)) {
      throw GameException('Vade ${b.depositTermsDays.join(', ')} günden biri olmalı.');
    }
    if (amountKurus < b.depositMinKurus) {
      throw GameException('En az ${formatMoney(b.depositMinKurus, whole: true)} mevduat açabilirsin.');
    }
    if (amountKurus % b.depositStepKurus != 0) {
      throw GameException('Mevduat tutarı ${formatMoney(b.depositStepKurus, whole: true)} katı olmalı.');
    }

    final state = nextRevisionState(base);
    final ledger = LedgerWriter(state, txDay: state.currentDayNumber, maxRecentTransactions: b.maxRecentTransactions);
    if (!ledger.canAfford(amountKurus)) {
      throw GameException('Yeterli nakit yok. Kullanılabilir nakit: ${formatMoney(ledger.cash, whole: true)}.');
    }
    final deposit = Deposit(
      id: state.allocateId('dep'),
      bankId: bankId,
      principalKurus: amountKurus,
      annualRateBps: bank.depositRateBps,
      openDay: state.currentDayNumber,
      maturityDay: state.day + termDays,
    );
    state.finance.deposits.add(deposit);
    ledger.post('deposit_open', '${bank.name} vadeli mevduat açıldı', (tx) {
      tx.debit(Accounts.deposits, amountKurus);
      tx.credit(Accounts.cash, amountKurus);
    }, relatedId: deposit.id);
    LedgerMath.assertBalanced(state);
    final interest = LedgerMath.depositInterest(amountKurus, bank.depositRateBps, termDays);
    return CommandOutcome(
      state: state,
      journal: List.unmodifiable(ledger.journal),
      message: '${formatMoney(amountKurus, whole: true)} vadeli mevduata bağlandı. Tahmini faiz: ${formatMoney(interest, whole: true)}.',
    );
  }

  static CommandOutcome withdrawDeposit({
    required GameState base,
    required GameContent content,
    required String depositId,
  }) {
    final state = nextRevisionState(base);
    final deposit = state.finance.deposits.where((d) => d.id == depositId).firstOrNull;
    if (deposit == null) throw const GameException('Mevduat bulunamadı.');
    final b = content.balance;
    final ledger = LedgerWriter(state, txDay: state.currentDayNumber, maxRecentTransactions: b.maxRecentTransactions);
    final accrued = deposit.accruedInterestKurus;
    ledger.post('deposit_withdraw', '${content.bankName(deposit.bankId)} mevduat erken bozuldu', (tx) {
      tx.debit(Accounts.cash, deposit.principalKurus);
      tx.credit(Accounts.deposits, deposit.principalKurus);
      if (accrued > 0) {
        tx.debit(Accounts.interestIncome, accrued);
        tx.credit(Accounts.interestReceivable, accrued);
      }
    }, relatedId: deposit.id);
    state.finance.deposits.removeWhere((d) => d.id == depositId);
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: List.unmodifiable(ledger.journal),
      message: 'Mevduat erken bozuldu. Anapara kasaya döndü; tahakkuk etmiş faiz kaybedildi.',
    );
  }
}
