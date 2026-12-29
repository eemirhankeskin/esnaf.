int _int(Map<String, dynamic> j, String k) => (j[k] as num).round();

class Company {
  Company({
    required this.id,
    required this.name,
    required this.legalType,
    required this.foundedDay,
    required this.reputation,
  });

  String id;
  String name;
  String legalType;
  int foundedDay;
  int reputation;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'legalType': legalType,
        'foundedDay': foundedDay,
        'reputation': reputation,
      };

  factory Company.fromJson(Map<String, dynamic> j) => Company(
        id: j['id'] as String,
        name: j['name'] as String,
        legalType: j['legalType'] as String,
        foundedDay: _int(j, 'foundedDay'),
        reputation: _int(j, 'reputation'),
      );
}

class Store {
  Store({
    required this.id,
    required this.companyId,
    required this.name,
    required this.locationId,
    required this.capacityUnits,
    this.propertyId = '',
    this.owned = false,
  });

  String id;
  String companyId;
  String name;
  String locationId;
  int capacityUnits;

  /// İşletmenin bulunduğu gayrimenkul ilanı (properties.json kimliği).
  String propertyId;

  /// Dükkân satın alındıysa true; bu durumda kira gideri işlemez.
  bool owned;

  Map<String, dynamic> toJson() => {
        'id': id,
        'companyId': companyId,
        'name': name,
        'locationId': locationId,
        'capacityUnits': capacityUnits,
        'propertyId': propertyId,
        'owned': owned,
      };

  factory Store.fromJson(Map<String, dynamic> j) => Store(
        id: j['id'] as String,
        companyId: j['companyId'] as String,
        name: j['name'] as String,
        locationId: j['locationId'] as String,
        capacityUnits: _int(j, 'capacityUnits'),
        propertyId: j['propertyId'] as String? ?? '',
        owned: j['owned'] as bool? ?? false,
      );
}

class ProductState {
  ProductState({
    required this.productId,
    required this.priceKurus,
    required this.minStock,
    this.stockUnits = 0,
    this.totalCostKurus = 0,
    this.soldTotal = 0,
    this.lastSoldDay = 0,
  });

  String productId;
  int priceKurus;
  int minStock;
  int stockUnits;

  /// Elde kalan stokların toplam maliyeti; ağırlıklı ortalama maliyet buradan türetilir.
  int totalCostKurus;
  int soldTotal;
  int lastSoldDay;

  int get averageCostKurus => stockUnits <= 0 ? 0 : (totalCostKurus / stockUnits).round();

  Map<String, dynamic> toJson() => {
        'productId': productId,
        'priceKurus': priceKurus,
        'minStock': minStock,
        'stockUnits': stockUnits,
        'totalCostKurus': totalCostKurus,
        'soldTotal': soldTotal,
        'lastSoldDay': lastSoldDay,
      };

  factory ProductState.fromJson(Map<String, dynamic> j) => ProductState(
        productId: j['productId'] as String,
        priceKurus: _int(j, 'priceKurus'),
        minStock: _int(j, 'minStock'),
        stockUnits: _int(j, 'stockUnits'),
        totalCostKurus: _int(j, 'totalCostKurus'),
        soldTotal: _int(j, 'soldTotal'),
        lastSoldDay: _int(j, 'lastSoldDay'),
      );
}

class SupplierOrder {
  SupplierOrder({
    required this.id,
    required this.supplierId,
    required this.offerId,
    required this.productId,
    required this.quantity,
    required this.unitPriceKurus,
    required this.totalCostKurus,
    required this.orderedDay,
    required this.arrivalDay,
  });

  String id;
  String supplierId;
  String offerId;
  String productId;
  int quantity;
  int unitPriceKurus;
  int totalCostKurus;
  int orderedDay;
  int arrivalDay;

  Map<String, dynamic> toJson() => {
        'id': id,
        'supplierId': supplierId,
        'offerId': offerId,
        'productId': productId,
        'quantity': quantity,
        'unitPriceKurus': unitPriceKurus,
        'totalCostKurus': totalCostKurus,
        'orderedDay': orderedDay,
        'arrivalDay': arrivalDay,
      };

  factory SupplierOrder.fromJson(Map<String, dynamic> j) => SupplierOrder(
        id: j['id'] as String,
        supplierId: j['supplierId'] as String,
        offerId: j['offerId'] as String,
        productId: j['productId'] as String,
        quantity: _int(j, 'quantity'),
        unitPriceKurus: _int(j, 'unitPriceKurus'),
        totalCostKurus: _int(j, 'totalCostKurus'),
        orderedDay: _int(j, 'orderedDay'),
        arrivalDay: _int(j, 'arrivalDay'),
      );
}

class Employee {
  Employee({
    required this.id,
    required this.name,
    required this.age,
    required this.role,
    required this.salaryKurus,
    required this.skill,
    required this.hiredDay,
    this.satisfaction = 70,
    this.loyalty = 60,
    this.lastRaiseDay = 0,
  });

  String id;
  String name;
  int age;
  String role;
  int salaryKurus;
  int skill;
  int satisfaction;
  int loyalty;
  int hiredDay;
  int lastRaiseDay;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'age': age,
        'role': role,
        'salaryKurus': salaryKurus,
        'skill': skill,
        'satisfaction': satisfaction,
        'loyalty': loyalty,
        'hiredDay': hiredDay,
        'lastRaiseDay': lastRaiseDay,
      };

  factory Employee.fromJson(Map<String, dynamic> j) => Employee(
        id: j['id'] as String,
        name: j['name'] as String,
        age: _int(j, 'age'),
        role: j['role'] as String,
        salaryKurus: _int(j, 'salaryKurus'),
        skill: _int(j, 'skill'),
        satisfaction: _int(j, 'satisfaction'),
        loyalty: _int(j, 'loyalty'),
        hiredDay: _int(j, 'hiredDay'),
        lastRaiseDay: _int(j, 'lastRaiseDay'),
      );
}

class SegmentMetric {
  SegmentMetric({required this.segmentId, required this.satisfaction, required this.loyalty});

  String segmentId;
  int satisfaction;
  int loyalty;

  Map<String, dynamic> toJson() => {'segmentId': segmentId, 'satisfaction': satisfaction, 'loyalty': loyalty};

  factory SegmentMetric.fromJson(Map<String, dynamic> j) => SegmentMetric(
        segmentId: j['segmentId'] as String,
        satisfaction: _int(j, 'satisfaction'),
        loyalty: _int(j, 'loyalty'),
      );
}

class CustomerState {
  CustomerState({required this.segments});

  Map<String, SegmentMetric> segments;

  int get averageSatisfaction {
    if (segments.isEmpty) return 0;
    final total = segments.values.fold<int>(0, (a, b) => a + b.satisfaction);
    return (total / segments.length).round();
  }

  int get averageLoyalty {
    if (segments.isEmpty) return 0;
    final total = segments.values.fold<int>(0, (a, b) => a + b.loyalty);
    return (total / segments.length).round();
  }

  Map<String, dynamic> toJson() => {
        'segments': {for (final e in segments.entries) e.key: e.value.toJson()},
      };

  factory CustomerState.fromJson(Map<String, dynamic> j) {
    final raw = (j['segments'] as Map).cast<String, dynamic>();
    return CustomerState(
      segments: raw.map((k, v) => MapEntry(k, SegmentMetric.fromJson(Map<String, dynamic>.from(v as Map)))),
    );
  }
}
