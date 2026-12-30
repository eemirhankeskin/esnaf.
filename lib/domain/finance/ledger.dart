import 'dart:math' as math;

import '../../core/game_exception.dart';
import '../content/content_models.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';

/// Tek bir muhasebe işlemini borç/alacak satırlarıyla kurar.
class TxBuilder {
  final List<LedgerLine> lines = [];

  void debit(String account, int amount) {
    if (amount <= 0) return;
    _checkAccount(account);
    lines.add(LedgerLine(account: account, debitKurus: amount));
  }

  void credit(String account, int amount) {
    if (amount <= 0) return;
    _checkAccount(account);
    lines.add(LedgerLine(account: account, creditKurus: amount));
  }

  void _checkAccount(String account) {
    if (!Accounts.all.contains(account)) {
      throw StateError('Tanımsız muhasebe hesabı: $account');
    }
  }
}

/// Nakit, stok ve kâr yalnızca bu yazıcı üzerinden değişir.
/// Her işlem borç = alacak ve kasa >= 0 koşullarını sağlamak zorundadır.
class LedgerWriter {
  LedgerWriter(
    this.state, {
    required this.txDay,
    required this.maxRecentTransactions,
  });

  final GameState state;
  final int txDay;
  final int maxRecentTransactions;
  final List<LedgerTx> journal = [];
  int _seq = 0;

  int get cash => state.finance.balance(Accounts.cash);

  int netCashDelta(Iterable<LedgerLine> lines) => lines.fold<int>(0, (sum, l) {
        if (l.account != Accounts.cash) return sum;
        return sum + l.debitKurus - l.creditKurus;
      });

  bool canAfford(int amountKurus) => cash >= amountKurus;

  /// Bir işlem likit nakdi azaltıyorsa önce serbest nakit, sonra sırayla
  /// vadesiz banka hesapları kullanılır. [cashFromBankId] verilirse azalış
  /// yalnızca o bankanın vadesiz hesabından karşılanır (ör. transfer ücreti).
  LedgerTx post(
    String type,
    String description,
    void Function(TxBuilder b) build, {
    String? relatedId,
    String? cashFromBankId,
  }) {
    final builder = TxBuilder();
    build(builder);
    final lines = builder.lines;
    if (lines.isEmpty) {
      throw StateError('Boş muhasebe işlemi: $type');
    }
    final debitTotal = lines.fold<int>(0, (a, l) => a + l.debitKurus);
    final creditTotal = lines.fold<int>(0, (a, l) => a + l.creditKurus);
    if (debitTotal != creditTotal) {
      throw StateError('Dengesiz muhasebe işlemi ($type): borç $debitTotal, alacak $creditTotal');
    }

    final cashBefore = cash;
    final delta = netCashDelta(lines);
    final cashAfter = cashBefore + delta;
    if (cashAfter < 0) {
      throw const GameException('Yeterli nakit yok.');
    }

    final banking = state.banking;
    final balances = banking.demandBalances;
    final totalDemandBefore = banking.totalDemand;
    if (cashBefore < totalDemandBefore) {
      throw StateError('Vadesiz hesap bakiyeleri toplam likit nakdi aşıyor.');
    }

    // Uygulanacak vadesiz hesap değişikliklerini önce doğrula.
    final demandDeltas = <String, int>{};
    if (delta < 0) {
      var remaining = -delta;
      if (cashFromBankId != null) {
        final available = balances[cashFromBankId] ?? 0;
        if (available < remaining) {
          throw const GameException('Bu bankadaki vadesiz bakiye yetersiz.');
        }
        demandDeltas[cashFromBankId] = -remaining;
        remaining = 0;
      } else {
        final freeBefore = cashBefore - totalDemandBefore;
        remaining -= math.min(freeBefore, remaining);
        if (remaining > 0) {
          final ids = balances.keys.toList()..sort();
          for (final id in ids) {
            if (remaining <= 0) break;
            final take = math.min(balances[id]!, remaining);
            if (take > 0) {
              demandDeltas[id] = (demandDeltas[id] ?? 0) - take;
              remaining -= take;
            }
          }
        }
        if (remaining > 0) throw const GameException('Yeterli bakiye yok.');
      }
    }

    final accounts = state.finance.accounts;
    for (final line in lines) {
      accounts[line.account] = (accounts[line.account] ?? 0) + line.debitKurus - line.creditKurus;
    }
    for (final entry in demandDeltas.entries) {
      balances[entry.key] = (balances[entry.key] ?? 0) + entry.value;
    }

    final tx = LedgerTx(
      id: 'tx_${state.revision}_${_seq++}',
      day: txDay,
      type: type,
      description: description,
      relatedId: relatedId,
      lines: lines,
    );
    journal.add(tx);
    state.finance.recentTransactions.insert(0, tx);
    if (state.finance.recentTransactions.length > maxRecentTransactions) {
      state.finance.recentTransactions.removeRange(maxRecentTransactions, state.finance.recentTransactions.length);
    }
    return tx;
  }
}

/// Bilanço, kârlılık, kredi limiti ve şirket değeri gibi türetilmiş finansal büyüklükler.
abstract final class LedgerMath {
  static int balance(GameState state, String account) => state.finance.balance(account);

  static int totalAssets(GameState state) =>
      Accounts.assetAccounts.fold<int>(0, (sum, a) => sum + balance(state, a));

  static int totalLiabilities(GameState state) =>
      -Accounts.liabilityAccounts.fold<int>(0, (sum, a) => sum + balance(state, a));

  static int netAssets(GameState state) => totalAssets(state) - totalLiabilities(state);

  static int capital(GameState state) => -balance(state, Accounts.capital);

  /// Sahiplik dışı kişisel çekimler (özkaynaktan çıkan tutar, pozitif gösterilir).
  static int drawings(GameState state) => balance(state, Accounts.drawings);

  static int cumulativeProfit(GameState state) {
    final income = Accounts.incomeAccounts.fold<int>(0, (sum, a) => sum + balance(state, a));
    final expense = Accounts.expenseAccounts.fold<int>(0, (sum, a) => sum + balance(state, a));
    return -(income + expense);
  }

  static int retainedProfit(GameState state) => cumulativeProfit(state);

  static int totalEquity(GameState state) => capital(state) - drawings(state) + retainedProfit(state);

  /// Tüm hesapların borç-alacak toplamı sıfır olmalıdır.
  static void assertBalanced(GameState state) {
    final trialBalance = Accounts.all.fold<int>(0, (sum, a) => sum + balance(state, a));
    if (trialBalance != 0) {
      throw StateError('Muhasebe dengesi bozuk: fark $trialBalance kuruş');
    }
    if (balance(state, Accounts.cash) < 0) {
      throw StateError('Kasa negatif olamaz.');
    }
    if (state.banking.totalDemand > balance(state, Accounts.cash)) {
      throw StateError('Vadesiz hesap bakiyeleri toplam likit nakdi aşıyor.');
    }
    for (final entry in state.banking.demandBalances.entries) {
      if (entry.value < 0) {
        throw StateError('Vadesiz hesap bakiyesi negatif olamaz: ${entry.key}');
      }
    }
    if (balance(state, Accounts.posReceivable) != state.banking.pendingPosNetKurus) {
      throw StateError('POS alacağı bekleyen tahsilatlarla uyuşmuyor.');
    }
    if (balance(state, Accounts.posReceivable) < 0) {
      throw StateError('POS tahsilat alacağı negatif olamaz.');
    }
    if (netAssets(state) != totalEquity(state)) {
      throw StateError('Bilanço eşitliği bozuk: varlık-borç ${netAssets(state)}, özkaynak ${totalEquity(state)}');
    }
  }

  static Map<String, int> pnlBalances(GameState state) => {
        for (final a in [...Accounts.incomeAccounts, ...Accounts.expenseAccounts]) a: balance(state, a),
      };

  /// Son 30 günün (veya mevcut tüm günlerin) toplam net kârı.
  static int trailingProfit(GameState state, {int days = 30}) {
    if (state.reports.isEmpty) return 0;
    final start = math.max(0, state.reports.length - days);
    return state.reports.sublist(start).fold<int>(0, (sum, r) => sum + r.netProfitKurus);
  }

  static int annualizedProfit(GameState state) => (trailingProfit(state) * 365 / 30).round();

  /// Yönetim amaçlı tahmini şirket değeri; muhasebe değeri net varlıklardır.
  static int companyValue(GameState state, GameContent content) {
    final profit = math.max(0, annualizedProfit(state));
    final goodwill = (profit * content.balance.companyValueProfitMultipleBps / 10000).round();
    return netAssets(state) + goodwill;
  }

  /// 0–1900 kredi notunu %45–%100 arası limite çevirir.
  static int creditLimitFactorBps(GameState state) {
    final score = state.finance.creditScore.clamp(0, 1900);
    return 4500 + (score * 5500 ~/ 1900);
  }

  /// Toplam kalan kredi limiti (kuruş).
  static int availableLoanLimit(GameState state, GameContent content) {
    final b = content.balance;
    final assetPart = math.max(0, netAssets(state)) * b.loanLimitNetAssetBps ~/ 10000;
    final profitPart = math.max(0, trailingProfit(state)) * b.loanLimitProfitMultipleBps ~/ 10000;
    // Kuruluş kredisi tabanı: net varlık ve kâr düşükken de asgari kredi kapasitesi tanır.
    final operatingBase = math.max(assetPart + profitPart, b.startupLoanLimitKurus);
    final base = operatingBase * creditLimitFactorBps(state) ~/ 10000;
    final used = state.finance.loans.fold<int>(0, (sum, l) => sum + l.outstandingPrincipalKurus);
    final raw = math.max(0, base - used);
    final step = b.loanStepKurus;
    return step <= 0 ? raw : (raw ~/ step) * step;
  }

  /// Eşit taksitli kredi aylık taksiti (aylık faiz = yıllık / 12).
  static int monthlyInstallment(int principalKurus, int annualRateBps, int termMonths) {
    if (termMonths <= 0 || principalKurus <= 0) return 0;
    final monthlyRate = annualRateBps / 10000 / 12;
    if (monthlyRate == 0) return (principalKurus / termMonths).round();
    final factor = math.pow(1 + monthlyRate, termMonths).toDouble();
    return (principalKurus * monthlyRate * factor / (factor - 1)).round();
  }

  static int monthlyInterest(int outstandingPrincipalKurus, int annualRateBps) =>
      (outstandingPrincipalKurus * annualRateBps / 10000 / 12).round();

  static int depositInterest(int principalKurus, int annualRateBps, int termDays) =>
      (principalKurus * annualRateBps * termDays / (10000 * 365)).round();

  static int depositDailyInterest(int principalKurus, int annualRateBps) =>
      (principalKurus * annualRateBps / (10000 * 365)).round();

  static int latePenalty(int installmentKurus, int annualRateBps) {
    final p = (installmentKurus * annualRateBps / (10000 * 365)).round();
    return math.max(1, p);
  }

  static int cash(GameState state) => balance(state, Accounts.cash);

  /// Banka vadesiz hesaplarına bağlanmamış, serbestçe kullanılabilir nakit.
  static int freeCash(GameState state) => cash(state) - state.banking.totalDemand;

  static int payables(GameState state) => -[
        Accounts.wagesPayable,
        Accounts.rentPayable,
        Accounts.utilitiesPayable,
        Accounts.otherPayable,
        Accounts.bakeryPayable,
      ].fold<int>(0, (sum, a) => sum + balance(state, a));

  static int loanPrincipal(GameState state) => -balance(state, Accounts.loanPrincipal);
  static int loanLateFees(GameState state) => -balance(state, Accounts.lateFees);
}
