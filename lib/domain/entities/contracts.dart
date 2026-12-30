int _i(Map<String, dynamic> j, String k, [int fallback = 0]) => (j[k] as num?)?.round() ?? fallback;

/// Sözleşme maddesi. [kind] tipli sonucu belirler; [description] oyuncuya gösterilen metindir.
class ContractClause {
  ContractClause({
    required this.id,
    required this.kind,
    required this.title,
    required this.description,
    Map<String, int>? params,
  }) : params = params ?? {};

  final String id;
  final String kind;
  final String title;
  final String description;
  final Map<String, int> params;

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind,
        'title': title,
        'description': description,
        'params': params,
      };

  factory ContractClause.fromJson(Map<String, dynamic> j) => ContractClause(
        id: j['id'] as String,
        kind: j['kind'] as String,
        title: j['title'] as String,
        description: j['description'] as String,
        params: ((j['params'] as Map?) ?? const {}).map((k, v) => MapEntry(k as String, (v as num).round())),
      );
}

/// Kira (`kira`) veya gayrimenkul satın alma (`satin_alma`) sözleşmesi.
class Contract {
  Contract({
    required this.id,
    required this.kind,
    required this.propertyId,
    required this.propertyName,
    required this.title,
    required this.landlordName,
    required this.startDay,
    required this.endDay,
    required this.termMonths,
    required this.monthlyRentKurus,
    required this.depositKurus,
    required this.annualIncreaseBps,
    required this.earlyTerminationPenaltyMonths,
    required this.maintenanceResponsible,
    required this.status,
    this.nextIncreaseDay = 0,
    this.breachDays = 0,
    List<ContractClause>? clauses,
  }) : clauses = clauses ?? [];

  final String id;

  /// `kira` veya `satin_alma`.
  final String kind;
  final String propertyId;
  final String propertyName;
  final String title;
  final String landlordName;

  /// Sözleşmenin başladığı 1 tabanlı oyun günü.
  final int startDay;

  /// Sözleşmenin biteceği gün; 0 ise süresizdir.
  int endDay;
  int termMonths;

  /// Sözleşmedeki cari aylık kira (kuruş). Yıllık artış bu tutara uygulanır.
  int monthlyRentKurus;

  /// Sözleşme başında ödenen depozito (kuruş).
  final int depositKurus;

  /// Yıllık kira artış oranı (baz puan).
  final int annualIncreaseBps;

  /// Erken fesih tazminatı (aylık kira cinsinden).
  final int earlyTerminationPenaltyMonths;

  /// `kiraci` veya `malik`.
  final String maintenanceResponsible;

  /// `active`, `terminated`, `expired` veya `completed`.
  String status;

  /// Bir sonraki kira artışının uygulanacağı gün; 0 ise artış yoktur.
  int nextIncreaseDay;

  /// Kira ödenmeden geçen gün sayısı (ihlal takibi).
  int breachDays;

  final List<ContractClause> clauses;

  bool get isLease => kind == 'kira';
  bool get isActive => status == 'active';

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind,
        'propertyId': propertyId,
        'propertyName': propertyName,
        'title': title,
        'landlordName': landlordName,
        'startDay': startDay,
        'endDay': endDay,
        'termMonths': termMonths,
        'monthlyRentKurus': monthlyRentKurus,
        'depositKurus': depositKurus,
        'annualIncreaseBps': annualIncreaseBps,
        'earlyTerminationPenaltyMonths': earlyTerminationPenaltyMonths,
        'maintenanceResponsible': maintenanceResponsible,
        'status': status,
        'nextIncreaseDay': nextIncreaseDay,
        'breachDays': breachDays,
        'clauses': clauses.map((e) => e.toJson()).toList(),
      };

  factory Contract.fromJson(Map<String, dynamic> j) => Contract(
        id: j['id'] as String,
        kind: j['kind'] as String,
        propertyId: j['propertyId'] as String,
        propertyName: j['propertyName'] as String? ?? '',
        title: j['title'] as String? ?? '',
        landlordName: j['landlordName'] as String? ?? '',
        startDay: _i(j, 'startDay'),
        endDay: _i(j, 'endDay'),
        termMonths: _i(j, 'termMonths'),
        monthlyRentKurus: _i(j, 'monthlyRentKurus'),
        depositKurus: _i(j, 'depositKurus'),
        annualIncreaseBps: _i(j, 'annualIncreaseBps'),
        earlyTerminationPenaltyMonths: _i(j, 'earlyTerminationPenaltyMonths'),
        maintenanceResponsible: j['maintenanceResponsible'] as String? ?? 'kiraci',
        status: j['status'] as String? ?? 'active',
        nextIncreaseDay: _i(j, 'nextIncreaseDay'),
        breachDays: _i(j, 'breachDays'),
        clauses: ((j['clauses'] as List?) ?? const [])
            .map((e) => ContractClause.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

/// Oyuncunun Sahibi.com'da kendi dükkânı için oluşturduğu ilan.
class OwnListing {
  OwnListing({
    required this.id,
    required this.propertyId,
    required this.kind,
    required this.priceKurus,
    required this.day,
    this.active = true,
  });

  final String id;
  final String propertyId;

  /// `kira` veya `satis`.
  final String kind;
  final int priceKurus;
  final int day;
  bool active;

  Map<String, dynamic> toJson() => {
        'id': id,
        'propertyId': propertyId,
        'kind': kind,
        'priceKurus': priceKurus,
        'day': day,
        'active': active,
      };

  factory OwnListing.fromJson(Map<String, dynamic> j) => OwnListing(
        id: j['id'] as String,
        propertyId: j['propertyId'] as String? ?? 'prop_merkez',
        kind: j['kind'] as String? ?? 'kira',
        priceKurus: _i(j, 'priceKurus'),
        day: _i(j, 'day'),
        active: j['active'] as bool? ?? true,
      );
}

class ContractsState {
  ContractsState({List<Contract>? contracts, List<String>? favorites, Map<String, int>? negotiatedRents, List<OwnListing>? ownListings})
      : contracts = contracts ?? [],
        favorites = favorites ?? [],
        negotiatedRents = negotiatedRents ?? {},
        ownListings = ownListings ?? [];

  factory ContractsState.empty() => ContractsState();

  final List<Contract> contracts;

  /// Sahibi.com'da favorilenen mülk ilanları.
  final List<String> favorites;

  /// WhatsApp pazarlığıyla mülk bazında anlaşılan indirimli aylık kira (kuruş).
  final Map<String, int> negotiatedRents;

  /// Oyuncunun Sahibi.com'da verdiği kendi ilanları.
  final List<OwnListing> ownListings;

  List<OwnListing> get activeOwnListings => ownListings.where((l) => l.active).toList();

  /// Şu an yürürlükteki kira sözleşmesi (yoksa null).
  Contract? get activeLease {
    for (final c in contracts.reversed) {
      if (c.isLease && c.isActive) return c;
    }
    return null;
  }

  List<Contract> get leases => contracts.where((c) => c.isLease).toList();

  bool isFavorite(String propertyId) => favorites.contains(propertyId);

  Map<String, dynamic> toJson() => {
        'contracts': contracts.map((e) => e.toJson()).toList(),
        'favorites': favorites,
        'negotiatedRents': negotiatedRents,
        'ownListings': ownListings.map((e) => e.toJson()).toList(),
      };

  factory ContractsState.fromJson(Map<String, dynamic>? j) {
    if (j == null) return ContractsState.empty();
    return ContractsState(
      contracts: ((j['contracts'] as List?) ?? const [])
          .map((e) => Contract.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      favorites: ((j['favorites'] as List?) ?? const []).map((e) => e.toString()).toList(),
      negotiatedRents: ((j['negotiatedRents'] as Map?) ?? const {})
          .map((k, v) => MapEntry(k.toString(), (v as num).round())),
      ownListings: ((j['ownListings'] as List?) ?? const [])
          .map((e) => OwnListing.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }
}
