import '../../application/session/game_session.dart';
import '../../domain/content/content_models.dart';
import '../../domain/finance/bank_math.dart';
import '../../domain/finance/ledger.dart';

/// Banka uygulamasındaki kredi başvuru formunun ortak hesap özeti.
class LoanQuote {
  const LoanQuote({
    required this.bank,
    required this.term,
    required this.amount,
    required this.maxAmount,
    required this.limit,
    required this.isStartup,
    required this.minScoreFailed,
    required this.divisions,
    required this.step,
    required this.assessment,
  });

  final BankDef bank;
  final int term;
  final int amount;
  final int maxAmount;
  final int limit;
  final bool isStartup;
  final bool minScoreFailed;
  final int divisions;
  final int step;
  final LoanAssessment? assessment;

  bool get canApply => assessment != null;

  bool get approved => assessment?.approved ?? false;

  String get rejectionMessage =>
      assessment?.rejectionReason ?? 'Başvuru reddedildi.';
}

/// Yalnızca seçilen bankanın limit, not ve faiz şartlarına göre teklif hesaplar.
LoanQuote quoteBankLoan({
  required GameSession session,
  required String bankId,
  int? selectedTerm,
  int? selectedAmount,
}) {
  final content = session.content;
  final state = session.state;
  final b = content.balance;
  final bank = content.banksById[bankId]!;
  final term = selectedTerm ?? (b.loanTermsMonths.length > 1 ? b.loanTermsMonths[1] : b.loanTermsMonths.first);
  final score = state.finance.creditScore;
  final limit = BankMath.bankLoanLimit(state, content, bank);
  final minScoreFailed = score < bank.loanMinScore;
  final isStartup = state.finance.loans.isEmpty && LedgerMath.cash(state) == 0;
  if (limit < b.loanMinKurus) {
    return LoanQuote(
      bank: bank,
      term: term,
      amount: 0,
      maxAmount: 0,
      limit: limit,
      isStartup: isStartup,
      minScoreFailed: minScoreFailed,
      divisions: 0,
      step: b.loanStepKurus,
      assessment: null,
    );
  }
  final step = b.loanStepKurus;
  final maxAmount = ((limit ~/ step) * step).toInt();
  final startupSuggested = step > 0 && maxAmount >= 10000000 ? 10000000 : maxAmount;
  final baseDefault = isStartup ? startupSuggested : (b.loanMinKurus * 2);
  final defaultAmount = maxAmount < baseDefault ? maxAmount : baseDefault;
  final amount = (selectedAmount ?? defaultAmount).clamp(b.loanMinKurus, maxAmount).toInt();
  final assessment = BankMath.assessLoan(
    state: state,
    content: content,
    bank: bank,
    amountKurus: amount,
    termMonths: term,
  );
  final divisions = ((maxAmount - b.loanMinKurus) / step).round();
  return LoanQuote(
    bank: bank,
    term: term,
    amount: amount,
    maxAmount: maxAmount,
    limit: limit,
    isStartup: isStartup,
    minScoreFailed: minScoreFailed,
    divisions: divisions,
    step: step,
    assessment: assessment,
  );
}
