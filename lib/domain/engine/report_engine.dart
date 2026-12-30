import '../content/content_models.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../finance/ledger.dart';
import 'sales_engine.dart';

/// Günlük raporu defterdeki gelir/gider hesap değişimlerinden üretir.
/// Böylece gün arasında yapılan komut harcamaları da (ör. tazminat) rapora yansır.
abstract final class ReportEngine {
  static DailyReport build({
    required GameState state,
    required GameContent content,
    required int targetDay,
    required SalesDayResult sales,
  }) {
    final fin = state.finance;
    final baseline = fin.reportPnlBaseline;

    int expenseDelta(String account) => fin.balance(account) - (baseline[account] ?? 0);
    int incomeDelta(String account) => -(fin.balance(account) - (baseline[account] ?? 0));

    final revenue = incomeDelta(Accounts.sales);
    final interestIncome = incomeDelta(Accounts.interestIncome);
    final adRevenue = incomeDelta(Accounts.adRevenue);
    final salaryIncome = incomeDelta(Accounts.salaryIncome);
    final cogs = expenseDelta(Accounts.cogs);
    final salary = expenseDelta(Accounts.salary);
    final rent = expenseDelta(Accounts.rent);
    final utilities = expenseDelta(Accounts.utilities);
    final other = expenseDelta(Accounts.other) +
        expenseDelta(Accounts.posCommission) +
        expenseDelta(Accounts.bankFees);
    final severance = expenseDelta(Accounts.severance);
    final interestExpense = expenseDelta(Accounts.interest);
    final feeExpense = expenseDelta(Accounts.fees) + expenseDelta(Accounts.contractPenalty);

    final netProfit = revenue + interestIncome + adRevenue + salaryIncome - cogs - salary - rent - utilities - other - severance - interestExpense - feeExpense;

    fin.reportPnlBaseline = LedgerMath.pnlBalances(state);

    final report = DailyReport(
      day: targetDay,
      revenueKurus: revenue,
      cogsKurus: cogs,
      salaryKurus: salary,
      rentKurus: rent,
      utilitiesKurus: utilities,
      otherExpenseKurus: other,
      severanceKurus: severance,
      interestExpenseKurus: interestExpense,
      feeExpenseKurus: feeExpense,
      interestIncomeKurus: interestIncome,
      netProfitKurus: netProfit,
      cashEndKurus: fin.balance(Accounts.cash),
      inventoryValueKurus: fin.balance(Accounts.inventory),
      goodsInTransitKurus: fin.balance(Accounts.goodsInTransit),
      totalAssetsKurus: LedgerMath.totalAssets(state),
      totalLiabilitiesKurus: LedgerMath.totalLiabilities(state),
      netAssetsKurus: LedgerMath.netAssets(state),
      companyValueKurus: LedgerMath.companyValue(state, content),
      visitors: sales.visitors,
      buyers: sales.buyers,
      unitsSold: sales.unitsSold,
      unitsLost: sales.unitsLost,
      stockoutProducts: sales.stockoutProducts,
      avgSatisfaction: state.customers.averageSatisfaction,
      reputation: state.company.reputation,
      topProducts: sales.topProducts,
    );

    state.reports.add(report);
    final maxReports = content.balance.maxReports;
    if (state.reports.length > maxReports) {
      state.reports.removeRange(0, state.reports.length - maxReports);
    }
    return report;
  }
}
