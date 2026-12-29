import '../../core/game_exception.dart';
import '../../core/money.dart';
import '../content/content_models.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../finance/bank_math.dart';
import '../finance/banking_ops.dart';
import '../finance/ledger.dart';
import 'command_outcome.dart';

/// Kredi ve vadeli mevduat komutları. Banka bazlı değerlendirme, kredi notu,
/// müşteri ilişkisi ve banka hesapları burada yönetilir.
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

    final assessment = BankMath.assessLoan(
      state: base,
      content: content,
      bank: bank,
      amountKurus: amountKurus,
      termMonths: termMonths,
    );
    if (!assessment.approved) {
      throw GameException(assessment.rejectionReason ?? 'Kredi başvurusu reddedildi.');
    }

    final state = nextRevisionState(base);
    final ledger = LedgerWriter(state, txDay: state.currentDayNumber, maxRecentTransactions: b.maxRecentTransactions);
    BankingOps.ensureAccount(state, bankId);
    final relationship = BankingOps.relationship(state, bankId);
    final loan = Loan(
      id: state.allocateId('loan'),
      bankId: bankId,
      principalKurus: amountKurus,
      annualRateBps: assessment.annualRateBps,
      termMonths: termMonths,
      installmentKurus: assessment.installmentKurus,
      outstandingPrincipalKurus: amountKurus,
      remainingInstallments: termMonths,
      nextDueDay: state.day + b.monthlyDays,
    );
    state.finance.loans.add(loan);
    relationship.totalLoansTaken++;
    BankingOps.addPoints(state, bankId, 8);
    ledger.post('loan_draw', '${bank.name} kredisi kullanıldı', (tx) {
      tx.debit(Accounts.cash, amountKurus);
      tx.credit(Accounts.loanPrincipal, amountKurus);
    }, relatedId: loan.id);
    // Kredi tutarı doğrudan seçilen bankanın vadesiz hesabına yatırılır.
    BankingOps.creditDemand(state, bankId, amountKurus);
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: List.unmodifiable(ledger.journal),
      message: '${bank.name} kredisi onaylandı: ${formatMoney(amountKurus, whole: true)} hesabına yatırıldı. '
          'Aylık faiz ${formatRateBps(assessment.annualRateBps)} · taksit ${formatMoney(assessment.installmentKurus, whole: true)}.',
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
      throw GameException('Krediyi kapatmak için yeterli likit yok. Gereken: ${formatMoney(total, whole: true)}.');
    }
    final bankName = content.bankName(loan.bankId);
    ledger.post('loan_repay', '$bankName kredisi erken kapatıldı', (tx) {
      tx.debit(Accounts.loanPrincipal, loan.outstandingPrincipalKurus);
      tx.debit(Accounts.lateFees, loan.overduePenaltyKurus);
      tx.credit(Accounts.cash, total);
    }, relatedId: loan.id);
    state.finance.loans.removeWhere((l) => l.id == loanId);
    state.finance.creditScore = (state.finance.creditScore + 8).clamp(b.creditScoreMin, b.creditScoreMax);
    if (content.banksById.containsKey(loan.bankId)) {
      final rel = BankingOps.relationship(state, loan.bankId);
      rel.onTimePayments++;
      BankingOps.addPoints(state, loan.bankId, 6);
    }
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
      throw GameException('Yeterli likit yok. Kullanılabilir nakit: ${formatMoney(ledger.cash, whole: true)}.');
    }
    BankingOps.ensureAccount(state, bankId);
    final rateBps = BankMath.depositRateBps(state, content, bank, termDays);
    final deposit = Deposit(
      id: state.allocateId('dep'),
      bankId: bankId,
      principalKurus: amountKurus,
      annualRateBps: rateBps,
      openDay: state.currentDayNumber,
      maturityDay: state.day + termDays,
    );
    state.finance.deposits.add(deposit);
    ledger.post('deposit_open', '${bank.name} vadeli mevduat açıldı', (tx) {
      tx.debit(Accounts.deposits, amountKurus);
      tx.credit(Accounts.cash, amountKurus);
    }, relatedId: deposit.id);
    final rel = BankingOps.relationship(state, bankId);
    rel.depositOpenings++;
    BankingOps.addPoints(state, bankId, 3);
    LedgerMath.assertBalanced(state);
    final interest = LedgerMath.depositInterest(amountKurus, rateBps, termDays);
    return CommandOutcome(
      state: state,
      journal: List.unmodifiable(ledger.journal),
      message: '${bank.name} $termDays günlük mevduat: ${formatMoney(amountKurus, whole: true)} · '
          'yıllık ${formatRateBps(rateBps)} · tahmini faiz ${formatMoney(interest, whole: true)}.',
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
    // Erken bozulan mevduatın anaparası aynı bankanın vadesiz hesabına döner.
    BankingOps.creditDemand(state, deposit.bankId, deposit.principalKurus);
    state.finance.deposits.removeWhere((d) => d.id == depositId);
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: List.unmodifiable(ledger.journal),
      message: 'Mevduat erken bozuldu. ${formatMoney(deposit.principalKurus, whole: true)} anapara banka hesabına döndü; tahakkuk etmiş faiz kaybedildi.',
    );
  }
}
