import '../../core/game_clock.dart';
import 'banking.dart';
import 'career.dart';
import 'contracts.dart';
import 'economy.dart';
import 'finance.dart';
import 'game_time.dart';
import 'investments.dart';
import 'operations.dart';
import 'phone.dart';
import 'social.dart';
import 'tube.dart';
import 'vehicles.dart';
import 'world_map.dart';

class GameState {
  GameState({
    required this.revision,
    required this.seed,
    required this.nextId,
    required this.day,
    required this.time,
    required this.startYear,
    required this.startMonth,
    required this.startDay,
    required this.company,
    required this.store,
    required this.economy,
    required this.market,
    required this.products,
    required this.orders,
    required this.employees,
    required this.customers,
    required this.finance,
    required this.banking,
    required this.social,
    required this.contracts,
    required this.phone,
    required this.portfolio,
    required this.tube,
    required this.vehicles,
    required this.career,
    required this.businessStarted,
    required this.worldMap,
    required this.inbox,
    required this.reports,
    required this.lastShockDay,
    required this.eventCooldowns,
  });

  static const int stateVersion = 20;
  static const int contentVersion = 1;

  int revision;
  int seed;
  int nextId;

  /// Tamamlanmış oyun günü sayısı. 0 ise henüz gün işlenmedi; sıradaki gün 1'dir.
  int day;

  /// Sürekli oyun zamanı: mutlak dakika, mod (normal/action/sleep), aktif eylem.
  GameTimeState time;

  /// Gün içi saniye (eski alanlarla uyumluluk için türetilir).
  int get secondOfDay => time.secondOfDay;
  int startYear;
  int startMonth;
  int startDay;

  Company company;
  Store store;
  EconomyState economy;
  MarketState market;
  Map<String, ProductState> products;
  List<SupplierOrder> orders;
  List<Employee> employees;
  CustomerState customers;
  FinanceState finance;
  BankingState banking;
  SocialState social;
  ContractsState contracts;
  PhoneState phone;
  PortfolioState portfolio;
  TubeState tube;
  VehiclesState vehicles;
  CareerState career;

  /// Oyuncu henüz şirket kurmadıysa false; market/şirket motorları çalışmaz.
  bool businessStarted;
  WorldMapState worldMap;
  List<InboxMessage> inbox;
  List<DailyReport> reports;
  int lastShockDay;
  Map<String, int> eventCooldowns;

  int get currentDayNumber => day + 1;

  GameClock get clock => GameClock(startYear: startYear, startMonth: startMonth, startDay: startDay);

  /// Telefon durum çubuğunda gösterilen deterministik oyun saati (ör. "09:00").
  String get timeLabel => time.label;

  /// Durum çubuğunda gösterilen tarih + saat (ör. "7 Ocak · 14:35").
  String get dateTimeLabel =>
      '${clock.shortDate(clock.dateForUpcoming(time.dayIndex))} · $timeLabel';

  /// Bir zaman bloğu (3 saat) harcandığında saati ileri taşır.
  void advanceTimeForBlocks(int blocks) {
    if (blocks > 0) time.advanceMinutes(blocks * 180);
  }

  /// Eski adla uyumluluk: 1 blok harcandığında 3 saat ilerletir.
  void syncClockWithSlots() => advanceTimeForBlocks(1);

  DailyReport? get lastReport => reports.isEmpty ? null : reports.last;

  int get totalStockUnits => products.values.fold<int>(0, (a, p) => a + p.stockUnits);

  int get incomingUnits => orders.fold<int>(0, (a, o) => a + o.quantity);

  int get reservedCapacityUnits => totalStockUnits + incomingUnits;

  String allocateId(String prefix) {
    final id = '${prefix}_${nextId.toString().padLeft(5, '0')}';
    nextId++;
    return id;
  }

  GameState deepCopy() => GameState.fromJson(toJson());

  Map<String, dynamic> toJson() => {
        'stateVersion': stateVersion,
        'contentVersion': contentVersion,
        'revision': revision,
        'seed': seed,
        'nextId': nextId,
        'day': day,
        'time': time.toJson(),
        'start': {'year': startYear, 'month': startMonth, 'day': startDay},
        'company': company.toJson(),
        'store': store.toJson(),
        'economy': economy.toJson(),
        'market': market.toJson(),
        'products': products.values.map((e) => e.toJson()).toList(),
        'orders': orders.map((e) => e.toJson()).toList(),
        'employees': employees.map((e) => e.toJson()).toList(),
        'customers': customers.toJson(),
        'finance': finance.toJson(),
        'banking': banking.toJson(),
        'social': social.toJson(),
        'contracts': contracts.toJson(),
        'phone': phone.toJson(),
        'portfolio': portfolio.toJson(),
        'tube': tube.toJson(),
        'vehicles': vehicles.toJson(),
        'career': career.toJson(),
        'businessStarted': businessStarted,
        'worldMap': worldMap.toJson(),
        'inbox': inbox.map((e) => e.toJson()).toList(),
        'reports': reports.map((e) => e.toJson()).toList(),
        'lastShockDay': lastShockDay,
        'eventCooldowns': eventCooldowns,
      };

  factory GameState.fromJson(Map<String, dynamic> j) {
    int i(String k) => (j[k] as num).round();
    final start = Map<String, dynamic>.from(j['start'] as Map);
    final products = (j['products'] as List)
        .map((e) => ProductState.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    return GameState(
      revision: i('revision'),
      seed: i('seed'),
      nextId: i('nextId'),
      day: i('day'),
      time: GameTimeState.fromJson(
        j['time'] is Map ? Map<String, dynamic>.from(j['time'] as Map) : null,
        legacySecondOfDay: (j['secondOfDay'] as num?)?.round(),
        legacyDay: (j['day'] as num?)?.round() ?? 0,
      ),
      startYear: (start['year'] as num).round(),
      startMonth: (start['month'] as num).round(),
      startDay: (start['day'] as num).round(),
      company: Company.fromJson(Map<String, dynamic>.from(j['company'] as Map)),
      store: Store.fromJson(Map<String, dynamic>.from(j['store'] as Map)),
      economy: EconomyState.fromJson(Map<String, dynamic>.from(j['economy'] as Map)),
      market: MarketState.fromJson(Map<String, dynamic>.from(j['market'] as Map)),
      products: {for (final p in products) p.productId: p},
      orders: (j['orders'] as List)
          .map((e) => SupplierOrder.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      employees: (j['employees'] as List)
          .map((e) => Employee.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      customers: CustomerState.fromJson(Map<String, dynamic>.from(j['customers'] as Map)),
      finance: FinanceState.fromJson(Map<String, dynamic>.from(j['finance'] as Map)),
      banking: BankingState.fromJson(j['banking'] is Map ? Map<String, dynamic>.from(j['banking'] as Map) : null),
      social: SocialState.fromJson(j['social'] is Map ? Map<String, dynamic>.from(j['social'] as Map) : null),
      contracts: ContractsState.fromJson(j['contracts'] is Map ? Map<String, dynamic>.from(j['contracts'] as Map) : null),
      phone: PhoneState.fromJson(j['phone'] is Map ? Map<String, dynamic>.from(j['phone'] as Map) : null),
      portfolio: PortfolioState.fromJson(j['portfolio'] is Map ? Map<String, dynamic>.from(j['portfolio'] as Map) : null),
      tube: TubeState.fromJson(j['tube'] is Map ? Map<String, dynamic>.from(j['tube'] as Map) : null),
      vehicles: VehiclesState.fromJson(j['vehicles'] is Map ? Map<String, dynamic>.from(j['vehicles'] as Map) : null),
      career: CareerState.fromJson(j['career'] is Map ? Map<String, dynamic>.from(j['career'] as Map) : null),
      businessStarted: j['businessStarted'] as bool? ?? true,
      worldMap: WorldMapState.fromJson(j['worldMap'] is Map ? Map<String, dynamic>.from(j['worldMap'] as Map) : null),
      inbox: (j['inbox'] as List)
          .map((e) => InboxMessage.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      reports: (j['reports'] as List)
          .map((e) => DailyReport.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      lastShockDay: i('lastShockDay'),
      eventCooldowns: (j['eventCooldowns'] as Map).map((k, v) => MapEntry(k as String, (v as num).round())),
    );
  }
}
