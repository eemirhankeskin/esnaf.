import '../content/content_models.dart';
import '../entities/banking.dart';
import '../entities/economy.dart';
import '../entities/social.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../entities/operations.dart';

abstract final class NewGameFactory {
  static GameState create({required GameContent content, required int seed}) {
    final b = content.balance;
    final ng = content.newGame;
    final state = GameState(
      revision: 0,
      seed: seed,
      nextId: 1,
      day: 0,
      startYear: ng.startYear,
      startMonth: ng.startMonth,
      startDay: ng.startDay,
      company: Company(
        id: '',
        name: ng.companyName,
        legalType: 'sahis',
        foundedDay: 1,
        reputation: b.initialReputation,
      ),
      store: Store(
        id: '',
        companyId: '',
        name: ng.storeName,
        locationId: ng.locationId,
        capacityUnits: ng.capacityUnits,
      ),
      economy: EconomyState(
        cpiIndexMicros: b.initialCpiIndexMicros,
        monthlyInflationBps: b.initialMonthlyInflationBps,
        policyRateBps: b.initialPolicyRateBps,
        consumerConfidence: b.initialConfidence,
        unemploymentBps: b.initialUnemploymentBps,
        gdpGrowthBps: b.initialGdpGrowthBps,
        fxMicros: b.initialFxMicros,
        supplierCostIndexMicros: b.initialSupplierCostIndexMicros,
        wageIndexMicros: b.initialWageIndexMicros,
        demandIndexMicros: b.initialDemandIndexMicros,
      ),
      market: MarketState(competitorPriceIndexMicros: _competitorPriceIndex(content, b)),
      products: {
        for (final p in content.products)
          p.id: ProductState(
            productId: p.id,
            priceKurus: p.baseRetailKurus,
            minStock: p.defaultMinStock,
          ),
      },
      orders: [],
      employees: [],
      customers: CustomerState(
        segments: {
          for (final s in content.segments)
            s.id: SegmentMetric(
              segmentId: s.id,
              satisfaction: b.initialSegmentSatisfaction,
              loyalty: b.initialSegmentLoyalty,
            ),
        },
      ),
      finance: FinanceState(
        creditScore: b.creditScoreStart,
        accounts: Accounts.initialBalances(ng.startingCashKurus),
        loans: [],
        deposits: [],
        recentTransactions: [],
        reportPnlBaseline: {
          for (final a in [...Accounts.incomeAccounts, ...Accounts.expenseAccounts]) a: 0,
        },
      ),
      banking: BankingState(
        demandBalances: {},
        relationships: {for (final bank in content.banks) bank.id: BankRelationship(bankId: bank.id)},
        posBankId: null,
        posStartedDay: 0,
        posNextFeeDay: 0,
        pendingCardSettlements: [],
      ),
      social: SocialState(
        player: PlayerState.initial(),
        npcs: {
          for (final npc in content.npcs)
            npc.id: NpcState(
              id: npc.id,
              trust: npc.defaultTrust,
              relationship: npc.defaultRelationship,
              loyalty: npc.defaultLoyalty,
            ),
        },
        messages: [],
      ),
      inbox: [],
      reports: [],
      lastShockDay: -1000,
      eventCooldowns: {},
    );

    state.company.id = state.allocateId('company');
    state.store.id = state.allocateId('store');
    state.store.companyId = state.company.id;

    final first = ng.initialEmployee;
    state.employees.add(Employee(
      id: state.allocateId('emp'),
      name: first.name,
      age: first.age,
      role: 'Mağaza Çalışanı',
      salaryKurus: first.salaryKurus,
      skill: first.skill,
      hiredDay: 1,
    ));

    for (final m in ng.messages.reversed) {
      state.inbox.insert(
        0,
        InboxMessage(
          id: state.allocateId('msg'),
          day: 1,
          category: m.category,
          severity: m.severity,
          title: m.title,
          body: m.body,
          target: m.target,
        ),
      );
    }
    return state;
  }

  static int _competitorPriceIndex(GameContent content, BalanceConfig b) {
    if (content.competitors.isEmpty) return b.initialCompetitorPriceIndexMicros;
    final sum = content.competitors.fold<int>(0, (a, c) => a + c.priceIndexMicros);
    return (sum / content.competitors.length).round();
  }
}
