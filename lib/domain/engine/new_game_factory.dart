import '../../core/money.dart';
import '../content/content_models.dart';
import '../entities/banking.dart';
import '../entities/career.dart';
import '../entities/contracts.dart';
import '../entities/economy.dart';
import '../entities/social.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../entities/game_time.dart';
import '../entities/investments.dart';
import '../entities/operations.dart';
import '../entities/os_layout.dart';
import '../entities/phone.dart';
import '../entities/tube.dart';
import '../entities/vehicles.dart';
import '../entities/world_map.dart';

abstract final class NewGameFactory {
  static GameState create({
    required GameContent content,
    required int seed,
    bool individualStart = false,
    bool legacyAllApps = false,
    String? firstName,
    String? lastName,
    String? birthDate,
  }) {
    final b = content.balance;
    final ng = content.newGame;
    final player = PlayerState.initial();
    final fn = firstName?.trim() ?? '';
    final ln = lastName?.trim() ?? '';
    final bd = birthDate?.trim() ?? '';
    if (fn.isNotEmpty || ln.isNotEmpty) {
      player.firstName = fn;
      player.lastName = ln;
      if (player.hasName) player.name = player.fullName;
    }
    if (bd.isNotEmpty) player.birthDate = bd;
    final career = CareerState.initial();
    if (player.hasIdentity || player.hasName) career.fullName = player.fullName;
    final state = GameState(
      revision: 0,
      seed: seed,
      nextId: 1,
      day: 0,
      time: GameTimeState.initial(),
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
        propertyId: ng.propertyId,
        owned: false,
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
        cards: [],
      ),
      social: SocialState(
        player: player,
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
      contracts: ContractsState.empty(),
      phone: PhoneState(
        layout: legacyAllApps ? OsLayoutState.legacyAll() : OsLayoutState.fresh(),
      ),
      portfolio: PortfolioState.empty(),
      tube: TubeState.initial(),
      vehicles: VehiclesState.empty(),
      career: career,
      businessStarted: !individualStart,
      worldMap: WorldMapState.initial(),
      inbox: [],
      reports: [],
      lastShockDay: -1000,
      eventCooldowns: {},
    );

    state.company.id = state.allocateId('company');
    state.store.id = state.allocateId('store');
    state.store.companyId = state.company.id;

    // Mevcut dükkân devralınmış süresiz kira sözleşmesiyle başlar; kira bedeli
    // eski oyunlardaki piyasa kirasıyla birebir aynıdır.
    final initialProperty = ng.propertyId.isNotEmpty ? content.propertiesById[ng.propertyId] : content.properties.first;
    if (initialProperty != null) {
      state.store.propertyId = initialProperty.id;
      final location = content.location(state.store.locationId);
      final initialRent = (b.monthlyRentKurus * location.rentMultiplierBps / 10000).round();
      state.contracts.contracts.add(
        Contract(
          id: state.allocateId('contract'),
          kind: 'kira',
          propertyId: initialProperty.id,
          propertyName: initialProperty.name,
          title: 'Devralınan Kira Sözleşmesi',
          landlordName: initialProperty.landlordName,
          startDay: 1,
          endDay: 0,
          termMonths: 0,
          monthlyRentKurus: initialRent,
          depositKurus: 0,
          annualIncreaseBps: 0,
          earlyTerminationPenaltyMonths: 1,
          maintenanceResponsible: 'malik',
          status: 'active',
          nextIncreaseDay: 0,
          clauses: [
            ContractClause(
              id: 'rent',
              kind: 'rent',
              title: 'Kira bedeli',
              description: 'Aylık kira ${formatMoney(initialRent, whole: true)}; her ayın 5\'inde ödenir.',
              params: {'monthlyRentKurus': initialRent},
            ),
            ContractClause(
              id: 'term',
              kind: 'term',
              title: 'Süre',
              description: 'Süresiz devralınan sözleşme.',
              params: {'termMonths': 0},
            ),
            ContractClause(
              id: 'termination',
              kind: 'termination',
              title: 'Erken fesih',
              description: 'Erken çıkışta 1 aylık kira tutarında tazminat ödenir.',
              params: {'penaltyMonths': 1},
            ),
            ContractClause(
              id: 'maintenance',
              kind: 'maintenance',
              title: 'Bakım ve tadilat',
              description: 'Olağan bakım ve tadilat mülk sahibine aittir.',
              params: {'tenantPays': 0},
            ),
          ],
        ),
      );
    }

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
