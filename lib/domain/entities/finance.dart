int _int(Map<String, dynamic> j, String k) => (j[k] as num).round();

abstract final class Accounts {
  static const cash = 'asset.cash';
  static const inventory = 'asset.inventory';
  static const goodsInTransit = 'asset.goodsInTransit';
  static const posReceivable = 'asset.posReceivable';
  static const deposits = 'asset.deposits';
  static const interestReceivable = 'asset.interestReceivable';
  static const rentDeposit = 'asset.rentDeposit';
  static const property = 'asset.property';
  static const vehicles = 'asset.vehicles';
  static const investments = 'asset.investments';

  static const loanPrincipal = 'liability.loanPrincipal';
  static const lateFees = 'liability.lateFees';
  static const wagesPayable = 'liability.wagesPayable';
  static const rentPayable = 'liability.rentPayable';
  static const utilitiesPayable = 'liability.utilitiesPayable';
  static const otherPayable = 'liability.otherPayable';
  static const bakeryPayable = 'liability.bakeryPayable';
  static const creditCard = 'liability.creditCard';

  static const capital = 'equity.capital';
  static const drawings = 'equity.drawings';

  static const sales = 'income.sales';
  static const interestIncome = 'income.interest';
  static const investmentGain = 'income.investmentGain';
  static const dividendIncome = 'income.dividend';
  static const rentIncome = 'income.rent';
  static const adRevenue = 'income.adRevenue';
  static const salaryIncome = 'income.salary';

  static const cogs = 'expense.cogs';
  static const salary = 'expense.salary';
  static const rent = 'expense.rent';
  static const utilities = 'expense.utilities';
  static const other = 'expense.other';
  static const severance = 'expense.severance';
  static const interest = 'expense.interest';
  static const fees = 'expense.fees';
  static const posCommission = 'expense.posCommission';
  static const bankFees = 'expense.bankFees';
  static const contractPenalty = 'expense.contractPenalty';
  static const investmentLoss = 'expense.investmentLoss';

  static const assetAccounts = [cash, inventory, goodsInTransit, posReceivable, deposits, interestReceivable, rentDeposit, property, vehicles, investments];
  static const liabilityAccounts = [loanPrincipal, lateFees, wagesPayable, rentPayable, utilitiesPayable, otherPayable, bakeryPayable, creditCard];
  static const equityAccounts = [capital, drawings];
  static const incomeAccounts = [sales, interestIncome, investmentGain, dividendIncome, rentIncome, adRevenue, salaryIncome];
  static const expenseAccounts = [cogs, salary, rent, utilities, other, severance, interest, fees, posCommission, bankFees, contractPenalty, investmentLoss];

  static const all = [
    ...assetAccounts,
    ...liabilityAccounts,
    ...equityAccounts,
    ...incomeAccounts,
    ...expenseAccounts,
  ];

  static const labels = {
    cash: 'Kasa',
    inventory: 'Stok değeri',
    goodsInTransit: 'Yoldaki mal',
    posReceivable: 'POS tahsilat alacağı',
    deposits: 'Vadeli mevduat',
    interestReceivable: 'Faiz alacağı',
    rentDeposit: 'Kira depozitosu',
    property: 'Gayrimenkul',
    vehicles: 'Araçlar',
    investments: 'Hisse yatırımları',
    loanPrincipal: 'Kredi anaparası',
    lateFees: 'Gecikme ücretleri',
    wagesPayable: 'Ödenecek maaşlar',
    rentPayable: 'Ödenecek kira',
    utilitiesPayable: 'Ödenecek faturalar',
    otherPayable: 'Diğer ödenecekler',
    bakeryPayable: 'Fırın borcu',
    creditCard: 'Kredi kartı borcu',
    capital: 'Sermaye',
    drawings: 'Sahibe ödemeler',
    sales: 'Satış geliri',
    interestIncome: 'Faiz geliri',
    investmentGain: 'Hisse satış kârı',
    dividendIncome: 'Temettü geliri',
    rentIncome: 'Kira geliri',
    adRevenue: 'Reklam geliri',
    salaryIncome: 'Maaş geliri',
    cogs: 'Satılan malın maliyeti',
    salary: 'Personel gideri',
    rent: 'Kira gideri',
    utilities: 'Fatura gideri',
    other: 'Diğer işletme gideri',
    severance: 'Kıdem tazminatı',
    interest: 'Faiz gideri',
    fees: 'Gecikme / ücret gideri',
    posCommission: 'POS komisyon gideri',
    bankFees: 'Banka işlem giderleri',
    contractPenalty: 'Sözleşme fesih tazminatı',
    investmentLoss: 'Hisse satış zararı',
  };

  static Map<String, int> initialBalances(int startingCashKurus) => {
        for (final a in all) a: 0,
        cash: startingCashKurus,
        capital: -startingCashKurus,
      };
}

class LedgerLine {
  const LedgerLine({required this.account, this.debitKurus = 0, this.creditKurus = 0});

  final String account;
  final int debitKurus;
  final int creditKurus;

  Map<String, dynamic> toJson() => {'account': account, 'debitKurus': debitKurus, 'creditKurus': creditKurus};

  factory LedgerLine.fromJson(Map<String, dynamic> j) => LedgerLine(
        account: j['account'] as String,
        debitKurus: _int(j, 'debitKurus'),
        creditKurus: _int(j, 'creditKurus'),
      );
}

/// Çift kayıtlı muhasebe işlemi. Tüm satırların borç toplamı alacak toplamına eşittir.
class LedgerTx {
  LedgerTx({
    required this.id,
    required this.day,
    required this.type,
    required this.description,
    required this.lines,
    this.relatedId,
  });

  String id;
  int day;
  String type;
  String description;
  String? relatedId;
  List<LedgerLine> lines;

  int get amountKurus => lines.fold<int>(0, (a, l) => a + l.debitKurus);

  int get cashDeltaKurus => lines.fold<int>(0, (a, l) {
        if (l.account != Accounts.cash) return a;
        return a + l.debitKurus - l.creditKurus;
      });

  Map<String, dynamic> toJson() => {
        'id': id,
        'day': day,
        'type': type,
        'description': description,
        'relatedId': relatedId,
        'lines': lines.map((e) => e.toJson()).toList(),
      };

  factory LedgerTx.fromJson(Map<String, dynamic> j) => LedgerTx(
        id: j['id'] as String,
        day: _int(j, 'day'),
        type: j['type'] as String,
        description: j['description'] as String,
        relatedId: j['relatedId'] as String?,
        lines: (j['lines'] as List)
            .map((e) => LedgerLine.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

class Loan {
  Loan({
    required this.id,
    required this.bankId,
    required this.principalKurus,
    required this.annualRateBps,
    required this.termMonths,
    required this.installmentKurus,
    required this.outstandingPrincipalKurus,
    required this.remainingInstallments,
    required this.nextDueDay,
    this.overduePenaltyKurus = 0,
    this.wasLate = false,
    this.lateCount = 0,
  });

  String id;
  String bankId;
  int principalKurus;
  int annualRateBps;
  int termMonths;
  int installmentKurus;
  int outstandingPrincipalKurus;
  int remainingInstallments;
  int nextDueDay;
  int overduePenaltyKurus;
  bool wasLate;
  int lateCount;

  int get totalOutstandingKurus => outstandingPrincipalKurus + overduePenaltyKurus;

  Map<String, dynamic> toJson() => {
        'id': id,
        'bankId': bankId,
        'principalKurus': principalKurus,
        'annualRateBps': annualRateBps,
        'termMonths': termMonths,
        'installmentKurus': installmentKurus,
        'outstandingPrincipalKurus': outstandingPrincipalKurus,
        'remainingInstallments': remainingInstallments,
        'nextDueDay': nextDueDay,
        'overduePenaltyKurus': overduePenaltyKurus,
        'wasLate': wasLate,
        'lateCount': lateCount,
      };

  factory Loan.fromJson(Map<String, dynamic> j) => Loan(
        id: j['id'] as String,
        bankId: j['bankId'] as String,
        principalKurus: _int(j, 'principalKurus'),
        annualRateBps: _int(j, 'annualRateBps'),
        termMonths: _int(j, 'termMonths'),
        installmentKurus: _int(j, 'installmentKurus'),
        outstandingPrincipalKurus: _int(j, 'outstandingPrincipalKurus'),
        remainingInstallments: _int(j, 'remainingInstallments'),
        nextDueDay: _int(j, 'nextDueDay'),
        overduePenaltyKurus: _int(j, 'overduePenaltyKurus'),
        wasLate: j['wasLate'] as bool,
        lateCount: _int(j, 'lateCount'),
      );
}

class Deposit {
  Deposit({
    required this.id,
    required this.bankId,
    required this.principalKurus,
    required this.annualRateBps,
    required this.openDay,
    required this.maturityDay,
    this.accruedInterestKurus = 0,
  });

  String id;
  String bankId;
  int principalKurus;
  int annualRateBps;
  int openDay;
  int maturityDay;
  int accruedInterestKurus;

  Map<String, dynamic> toJson() => {
        'id': id,
        'bankId': bankId,
        'principalKurus': principalKurus,
        'annualRateBps': annualRateBps,
        'openDay': openDay,
        'maturityDay': maturityDay,
        'accruedInterestKurus': accruedInterestKurus,
      };

  factory Deposit.fromJson(Map<String, dynamic> j) => Deposit(
        id: j['id'] as String,
        bankId: j['bankId'] as String,
        principalKurus: _int(j, 'principalKurus'),
        annualRateBps: _int(j, 'annualRateBps'),
        openDay: _int(j, 'openDay'),
        maturityDay: _int(j, 'maturityDay'),
        accruedInterestKurus: _int(j, 'accruedInterestKurus'),
      );
}

class FinanceState {
  FinanceState({
    required this.creditScore,
    required this.accounts,
    required this.loans,
    required this.deposits,
    required this.recentTransactions,
    required this.reportPnlBaseline,
    this.overduePayableDays = 0,
    this.distressDays = 0,
    this.bankrupt = false,
  });

  int creditScore;
  Map<String, int> accounts;
  List<Loan> loans;
  List<Deposit> deposits;
  List<LedgerTx> recentTransactions;

  /// Son günlük rapordan sonraki gelir/gider hesap bakiyeleri.
  /// Komutlarla yapılan harcamalar bir sonraki günlük rapora dahil olur.
  Map<String, int> reportPnlBaseline;

  /// Ödeme gününden sonra ödenmemiş yükümlülükle geçen gün sayısı.
  int overduePayableDays;

  /// Özkaynak negatifken ödenmemiş borçla geçen üst üste gün sayısı.
  int distressDays;

  /// İflas bayrağı: true olduğunda bu kayıtta gün ilerletilemez.
  bool bankrupt;

  int balance(String account) => accounts[account] ?? 0;

  Map<String, dynamic> toJson() => {
        'creditScore': creditScore,
        'accounts': accounts,
        'loans': loans.map((e) => e.toJson()).toList(),
        'deposits': deposits.map((e) => e.toJson()).toList(),
        'recentTransactions': recentTransactions.map((e) => e.toJson()).toList(),
        'reportPnlBaseline': reportPnlBaseline,
        'overduePayableDays': overduePayableDays,
        'distressDays': distressDays,
        'bankrupt': bankrupt,
      };

  factory FinanceState.fromJson(Map<String, dynamic> j) => FinanceState(
        creditScore: _int(j, 'creditScore'),
        accounts: (j['accounts'] as Map).map((k, v) => MapEntry(k as String, (v as num).round())),
        loans: (j['loans'] as List).map((e) => Loan.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
        deposits: (j['deposits'] as List).map((e) => Deposit.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
        recentTransactions: (j['recentTransactions'] as List)
            .map((e) => LedgerTx.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        reportPnlBaseline: (j['reportPnlBaseline'] as Map? ??
                {for (final a in Accounts.incomeAccounts) a: 0, for (final a in Accounts.expenseAccounts) a: 0})
            .map((k, v) => MapEntry(k as String, (v as num).round())),
        overduePayableDays: (j['overduePayableDays'] as num?)?.round() ?? 0,
        distressDays: (j['distressDays'] as num?)?.round() ?? 0,
        bankrupt: j['bankrupt'] as bool? ?? false,
      );
}

class InboxMessage {
  InboxMessage({
    required this.id,
    required this.day,
    required this.category,
    required this.severity,
    required this.title,
    required this.body,
    required this.target,
    this.read = false,
  });

  String id;
  int day;
  String category;
  String severity;
  String title;
  String body;
  String target;
  bool read;

  Map<String, dynamic> toJson() => {
        'id': id,
        'day': day,
        'category': category,
        'severity': severity,
        'title': title,
        'body': body,
        'target': target,
        'read': read,
      };

  factory InboxMessage.fromJson(Map<String, dynamic> j) => InboxMessage(
        id: j['id'] as String,
        day: _int(j, 'day'),
        category: j['category'] as String,
        severity: j['severity'] as String,
        title: j['title'] as String,
        body: j['body'] as String,
        target: j['target'] as String,
        read: j['read'] as bool,
      );
}

class ProductSaleStat {
  const ProductSaleStat({
    required this.productId,
    required this.units,
    required this.revenueKurus,
    required this.profitKurus,
  });

  final String productId;
  final int units;
  final int revenueKurus;
  final int profitKurus;

  Map<String, dynamic> toJson() => {
        'productId': productId,
        'units': units,
        'revenueKurus': revenueKurus,
        'profitKurus': profitKurus,
      };

  factory ProductSaleStat.fromJson(Map<String, dynamic> j) => ProductSaleStat(
        productId: j['productId'] as String,
        units: _int(j, 'units'),
        revenueKurus: _int(j, 'revenueKurus'),
        profitKurus: _int(j, 'profitKurus'),
      );
}

class DailyReport {
  DailyReport({
    required this.day,
    required this.revenueKurus,
    required this.cogsKurus,
    required this.salaryKurus,
    required this.rentKurus,
    required this.utilitiesKurus,
    required this.otherExpenseKurus,
    required this.severanceKurus,
    required this.interestExpenseKurus,
    required this.feeExpenseKurus,
    required this.interestIncomeKurus,
    required this.netProfitKurus,
    required this.cashEndKurus,
    required this.inventoryValueKurus,
    required this.goodsInTransitKurus,
    required this.totalAssetsKurus,
    required this.totalLiabilitiesKurus,
    required this.netAssetsKurus,
    required this.companyValueKurus,
    required this.visitors,
    required this.buyers,
    required this.unitsSold,
    required this.unitsLost,
    required this.stockoutProducts,
    required this.avgSatisfaction,
    required this.reputation,
    required this.topProducts,
  });

  int day;
  int revenueKurus;
  int cogsKurus;
  int salaryKurus;
  int rentKurus;
  int utilitiesKurus;
  int otherExpenseKurus;
  int severanceKurus;
  int interestExpenseKurus;
  int feeExpenseKurus;
  int interestIncomeKurus;
  int netProfitKurus;
  int cashEndKurus;
  int inventoryValueKurus;
  int goodsInTransitKurus;
  int totalAssetsKurus;
  int totalLiabilitiesKurus;
  int netAssetsKurus;
  int companyValueKurus;
  int visitors;
  int buyers;
  int unitsSold;
  int unitsLost;
  int stockoutProducts;
  int avgSatisfaction;
  int reputation;
  List<ProductSaleStat> topProducts;

  int get totalExpenseKurus =>
      cogsKurus +
      salaryKurus +
      rentKurus +
      utilitiesKurus +
      otherExpenseKurus +
      severanceKurus +
      interestExpenseKurus +
      feeExpenseKurus;

  Map<String, dynamic> toJson() => {
        'day': day,
        'revenueKurus': revenueKurus,
        'cogsKurus': cogsKurus,
        'salaryKurus': salaryKurus,
        'rentKurus': rentKurus,
        'utilitiesKurus': utilitiesKurus,
        'otherExpenseKurus': otherExpenseKurus,
        'severanceKurus': severanceKurus,
        'interestExpenseKurus': interestExpenseKurus,
        'feeExpenseKurus': feeExpenseKurus,
        'interestIncomeKurus': interestIncomeKurus,
        'netProfitKurus': netProfitKurus,
        'cashEndKurus': cashEndKurus,
        'inventoryValueKurus': inventoryValueKurus,
        'goodsInTransitKurus': goodsInTransitKurus,
        'totalAssetsKurus': totalAssetsKurus,
        'totalLiabilitiesKurus': totalLiabilitiesKurus,
        'netAssetsKurus': netAssetsKurus,
        'companyValueKurus': companyValueKurus,
        'visitors': visitors,
        'buyers': buyers,
        'unitsSold': unitsSold,
        'unitsLost': unitsLost,
        'stockoutProducts': stockoutProducts,
        'avgSatisfaction': avgSatisfaction,
        'reputation': reputation,
        'topProducts': topProducts.map((e) => e.toJson()).toList(),
      };

  factory DailyReport.fromJson(Map<String, dynamic> j) {
    int i(String k) => _int(j, k);
    return DailyReport(
      day: i('day'),
      revenueKurus: i('revenueKurus'),
      cogsKurus: i('cogsKurus'),
      salaryKurus: i('salaryKurus'),
      rentKurus: i('rentKurus'),
      utilitiesKurus: i('utilitiesKurus'),
      otherExpenseKurus: i('otherExpenseKurus'),
      severanceKurus: i('severanceKurus'),
      interestExpenseKurus: i('interestExpenseKurus'),
      feeExpenseKurus: i('feeExpenseKurus'),
      interestIncomeKurus: i('interestIncomeKurus'),
      netProfitKurus: i('netProfitKurus'),
      cashEndKurus: i('cashEndKurus'),
      inventoryValueKurus: i('inventoryValueKurus'),
      goodsInTransitKurus: i('goodsInTransitKurus'),
      totalAssetsKurus: i('totalAssetsKurus'),
      totalLiabilitiesKurus: i('totalLiabilitiesKurus'),
      netAssetsKurus: i('netAssetsKurus'),
      companyValueKurus: i('companyValueKurus'),
      visitors: i('visitors'),
      buyers: i('buyers'),
      unitsSold: i('unitsSold'),
      unitsLost: i('unitsLost'),
      stockoutProducts: i('stockoutProducts'),
      avgSatisfaction: i('avgSatisfaction'),
      reputation: i('reputation'),
      topProducts: (j['topProducts'] as List)
          .map((e) => ProductSaleStat.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }
}
