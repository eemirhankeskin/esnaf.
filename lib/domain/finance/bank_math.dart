import 'dart:math' as math;

import '../content/content_models.dart';
import '../entities/banking.dart';
import '../entities/game_state.dart';
import 'ledger.dart';

class LoanAssessment {
  const LoanAssessment({
    required this.approved,
    required this.creditScore,
    required this.bankLimitKurus,
    required this.annualRateBps,
    required this.riskPremiumBps,
    required this.relationshipDiscountBps,
    required this.installmentKurus,
    required this.totalRepaymentKurus,
    this.rejectionReason,
  });

  final bool approved;
  final String? rejectionReason;
  final int creditScore;
  final int bankLimitKurus;
  final int annualRateBps;
  final int riskPremiumBps;
  final int relationshipDiscountBps;
  final int installmentKurus;
  final int totalRepaymentKurus;
}

/// Banka faizleri, kredi notu, kredi değerlendirmesi ve POS komisyon kuralları.
abstract final class BankMath {
  static String creditRatingLabel(int score) {
    if (score < 500) return 'Çok riskli';
    if (score < 800) return 'Riskli';
    if (score < 1100) return 'Orta';
    if (score < 1300) return 'İyi';
    if (score < 1500) return 'Çok iyi';
    if (score < 1700) return 'Mükemmel';
    return 'Üst düzey';
  }

  /// 0–1900 kredi notuna göre yıllık faiz risk primi (baz puan).
  static int riskPremiumBps(int score) {
    if (score < 500) return 1800;
    if (score < 800) return 1000;
    if (score < 1100) return 550;
    if (score < 1300) return 250;
    if (score < 1500) return 100;
    if (score < 1700) return 0;
    return -50;
  }

  static int relationshipLevel(BankRelationship? rel) => rel?.level ?? 0;

  static int relationshipRateDiscountBps(BankRelationship? rel, BankDef bank) {
    return math.min(100, relationshipLevel(rel) * bank.relationshipRateDiscountBps);
  }

  static int depositRateBps(GameState state, GameContent content, BankDef bank, int termDays) {
    final b = content.balance;
    final raw = state.economy.policyRateBps +
        bank.depositSpreadBps +
        (b.depositTermBonusesBps[termDays] ?? 0);
    return raw.clamp(b.depositRateFloorBps, b.depositRateCeilBps);
  }

  static int loanRateBps(
    GameState state,
    GameContent content,
    BankDef bank, {
    int? score,
    int? relationshipDiscountBps,
  }) {
    final b = content.balance;
    final effectiveScore = score ?? state.finance.creditScore;
    final discount = relationshipDiscountBps ??
        relationshipRateDiscountBps(state.banking.relationships[bank.id], bank);
    final raw = state.economy.policyRateBps + bank.loanSpreadBps + riskPremiumBps(effectiveScore) - discount;
    return raw.clamp(b.loanRateFloorBps, b.loanRateCeilBps);
  }

  /// İlişki seviyesine göre POS komisyonu (her seviye 5 baz puan, en çok 30 baz puan indirim).
  static int posCommissionBps(GameState state, BankDef bank) {
    final level = relationshipLevel(state.banking.relationships[bank.id]);
    final discount = math.min(30, level * 5);
    return math.max(50, bank.posCommissionBps - discount);
  }

  /// Bankanın bu şirkete açabileceği azami kredi (kuruş).
  static int bankLoanLimit(GameState state, GameContent content, BankDef bank) {
    if (state.finance.creditScore < bank.loanMinScore) return 0;
    final global = LedgerMath.availableLoanLimit(state, content);
    final raw = global * bank.loanLimitMultiplierBps ~/ 10000;
    final step = content.balance.loanStepKurus;
    return step <= 0 ? math.max(0, raw) : math.max(0, (raw ~/ step) * step);
  }

  static LoanAssessment assessLoan({
    required GameState state,
    required GameContent content,
    required BankDef bank,
    required int amountKurus,
    required int termMonths,
  }) {
    final score = state.finance.creditScore;
    final limit = bankLoanLimit(state, content, bank);
    final rel = state.banking.relationships[bank.id];
    final discount = relationshipRateDiscountBps(rel, bank);
    final risk = riskPremiumBps(score);
    final rate = loanRateBps(state, content, bank, score: score, relationshipDiscountBps: discount);
    final installment = LedgerMath.monthlyInstallment(amountKurus, rate, termMonths);

    String? rejection;
    if (score < bank.loanMinScore) {
      rejection = '${bank.name} en az ${bank.loanMinScore} kredi notu ister. Notun: $score.';
    } else if (bank.largeLoanThresholdKurus > 0 &&
        amountKurus > bank.largeLoanThresholdKurus &&
        score < bank.largeLoanMinScore) {
      rejection = '${bank.name} büyük tutarlı kredilerde en az ${bank.largeLoanMinScore} kredi notu ister.';
    } else if (amountKurus > limit) {
      rejection = 'Bu bankadaki kredi limitin yetersiz. Kullanılabilir limit: ${bankLimitLabel(limit)}.';
    }

    return LoanAssessment(
      approved: rejection == null,
      rejectionReason: rejection,
      creditScore: score,
      bankLimitKurus: limit,
      annualRateBps: rate,
      riskPremiumBps: risk,
      relationshipDiscountBps: discount,
      installmentKurus: installment,
      totalRepaymentKurus: installment * termMonths,
    );
  }

  static String bankLimitLabel(int kurus) {
    final lira = (kurus / 100).round();
    final s = lira.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buffer.write('.');
      buffer.write(s[i]);
    }
    return '₺$buffer';
  }

  /// Şirketin kârlılık, borçluluk, nakit akışı ve faaliyet süresine göre
  /// kredi notunun yöneleceği hedef puan. Gerçek not günlük olarak buna yaklaşır.
  static int creditScoreTarget(GameState state, GameContent content) {
    final b = content.balance;
    var target = 1000;

    // Faaliyet süresi: ilk yılda en fazla +220.
    target += math.min(220, state.day * 220 ~/ 365);

    // Borçluluk oranı: borç/varlık oranı arttıkça en fazla -320.
    final assets = LedgerMath.totalAssets(state);
    final liabilities = LedgerMath.totalLiabilities(state);
    if (assets > 0 && liabilities > 0) {
      final debtRatio = math.min(1.0, liabilities / assets);
      target -= (debtRatio * 320).round();
    }

    // Kârlılık: son 30 gün kârının özkaynağa yıllıklandırılmış getirisi.
    final equity = math.max(1, LedgerMath.netAssets(state));
    final trailing = LedgerMath.trailingProfit(state);
    final annualized = (trailing * 365 / 30).round();
    final annualReturnBps = (annualized * 10000 / equity).round();
    if (annualReturnBps > 0) {
      target += math.min(180, (annualReturnBps * 180 ~/ 10000));
    } else if (annualReturnBps < 0) {
      target -= math.min(180, (-annualReturnBps * 180 ~/ 10000));
    }

    // Nakit tamponu: sabit aylık giderlerin kaç ayını karşılayabildiği (en fazla +80).
    final fixedMonthly = b.monthlyRentKurus +
        state.employees.fold<int>(0, (a, e) => a + e.salaryKurus) +
        (b.baseDailyUtilitiesKurus + b.baseDailyOtherKurus) * 30;
    if (fixedMonthly > 0) {
      final bufferBps = LedgerMath.cash(state) * 10000 ~/ fixedMonthly;
      target += math.min(80, bufferBps * 80 ~/ 30000);
    }

    // Bankalarda biriken gecikmeli ödeme geçmişi.
    final lateHistory = state.banking.relationships.values.fold<int>(0, (a, r) => a + r.latePayments);
    target -= math.min(260, lateHistory * 25);

    // Ödenmemiş yükümlülükler (maaş, kira, fatura, fırın) kredi notu hedefini düşürür.
    target -= math.min(180, state.finance.overduePayableDays * 6);

    return target.clamp(b.creditScoreMin, b.creditScoreMax);
  }
}
