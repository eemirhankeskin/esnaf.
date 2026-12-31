int _i(Map<String, dynamic> m, String key, [int? fallback]) {
  final v = m[key];
  if (v is int) return v;
  if (v is num) return v.round();
  if (fallback != null) return fallback;
  throw FormatException('Eksik veya hatalı tam sayı alanı: $key');
}

List<int> _ints(dynamic value) => (value as List).map((e) => (e as num).round()).toList();

class BalanceConfig {
  BalanceConfig.fromJson(Map<String, dynamic> j)
      : initialReputation = _i(j, 'initialReputation'),
        maxEmployees = _i(j, 'maxEmployees'),
        maxInbox = _i(j, 'maxInbox'),
        maxRecentTransactions = _i(j, 'maxRecentTransactions'),
        maxReports = _i(j, 'maxReports'),
        employeeBaseSalaryKurus = _i(j, 'employeeBaseSalaryKurus'),
        severanceMonths = _i(j, 'severanceMonths'),
        monthlyRentKurus = _i(j, 'monthlyRentKurus'),
        baseDailyUtilitiesKurus = _i(j, 'baseDailyUtilitiesKurus'),
        baseDailyOtherKurus = _i(j, 'baseDailyOtherKurus'),
        payDay = _i(j, 'payDay'),
        monthlyDays = _i(j, 'monthlyDays'),
        baseTrafficUnits = _i(j, 'baseTrafficUnits'),
        staffCapacityVisitors = _i(j, 'staffCapacityVisitors'),
        weekendTrafficBps = _i(j, 'weekendTrafficBps'),
        weekdayTrafficBps = _i(j, 'weekdayTrafficBps'),
        initialSegmentSatisfaction = _i(j, 'initialSegmentSatisfaction'),
        initialSegmentLoyalty = _i(j, 'initialSegmentLoyalty'),
        initialCpiIndexMicros = _i(j, 'initialCpiIndexMicros'),
        initialMonthlyInflationBps = _i(j, 'initialMonthlyInflationBps'),
        inflationTargetBps = _i(j, 'inflationTargetBps'),
        initialPolicyRateBps = _i(j, 'initialPolicyRateBps'),
        initialConfidence = _i(j, 'initialConfidence'),
        initialUnemploymentBps = _i(j, 'initialUnemploymentBps'),
        initialGdpGrowthBps = _i(j, 'initialGdpGrowthBps'),
        initialFxMicros = _i(j, 'initialFxMicros'),
        initialSupplierCostIndexMicros = _i(j, 'initialSupplierCostIndexMicros'),
        initialWageIndexMicros = _i(j, 'initialWageIndexMicros'),
        initialDemandIndexMicros = _i(j, 'initialDemandIndexMicros'),
        initialCompetitorPriceIndexMicros = _i(j, 'initialCompetitorPriceIndexMicros'),
        shockMinDay = _i(j, 'shockMinDay'),
        shockDailyChanceBps = _i(j, 'shockDailyChanceBps'),
        shockCooldownDays = _i(j, 'shockCooldownDays'),
        priceMinKurus = _i(j, 'priceMinKurus'),
        priceMaxKurus = _i(j, 'priceMaxKurus'),
        maxOrderQty = _i(j, 'maxOrderQty'),
        companyValueProfitMultipleBps = _i(j, 'companyValueProfitMultipleBps'),
        loanLimitNetAssetBps = _i(j, 'loanLimitNetAssetBps'),
        loanLimitProfitMultipleBps = _i(j, 'loanLimitProfitMultipleBps'),
        startupLoanLimitKurus = _i(j, 'startupLoanLimitKurus'),
        creditScoreStart = _i(j, 'creditScoreStart'),
        creditScoreMin = _i(j, 'creditScoreMin'),
        creditScoreMax = _i(j, 'creditScoreMax'),
        loanMinKurus = _i(j, 'loanMinKurus'),
        loanStepKurus = _i(j, 'loanStepKurus'),
        loanTermsMonths = _ints(j['loanTermsMonths']),
        latePenaltyAnnualBps = _i(j, 'latePenaltyAnnualBps'),
        depositMinKurus = _i(j, 'depositMinKurus'),
        depositStepKurus = _i(j, 'depositStepKurus'),
        depositTermsDays = _ints(j['depositTermsDays']),
        depositTermBonusesBps = (j['depositTermBonusesBps'] as Map).map(
          (k, v) => MapEntry(int.parse(k.toString()), (v as num).round()),
        ),
        loanRateFloorBps = _i(j, 'loanRateFloorBps'),
        loanRateCeilBps = _i(j, 'loanRateCeilBps'),
        depositRateFloorBps = _i(j, 'depositRateFloorBps'),
        depositRateCeilBps = _i(j, 'depositRateCeilBps'),
        posCardBoostBps = _i(j, 'posCardBoostBps'),
        seasonProfiles = (j['seasonProfiles'] as Map).map(
          (k, v) => MapEntry(k as String, _ints(v)),
        );

  final int initialReputation;
  final int maxEmployees;
  final int maxInbox;
  final int maxRecentTransactions;
  final int maxReports;
  final int employeeBaseSalaryKurus;
  final int severanceMonths;
  final int monthlyRentKurus;
  final int baseDailyUtilitiesKurus;
  final int baseDailyOtherKurus;
  final int payDay;
  final int monthlyDays;
  final int baseTrafficUnits;
  final int staffCapacityVisitors;
  final int weekendTrafficBps;
  final int weekdayTrafficBps;
  final int initialSegmentSatisfaction;
  final int initialSegmentLoyalty;
  final int initialCpiIndexMicros;
  final int initialMonthlyInflationBps;
  final int inflationTargetBps;
  final int initialPolicyRateBps;
  final int initialConfidence;
  final int initialUnemploymentBps;
  final int initialGdpGrowthBps;
  final int initialFxMicros;
  final int initialSupplierCostIndexMicros;
  final int initialWageIndexMicros;
  final int initialDemandIndexMicros;
  final int initialCompetitorPriceIndexMicros;
  final int shockMinDay;
  final int shockDailyChanceBps;
  final int shockCooldownDays;
  final int priceMinKurus;
  final int priceMaxKurus;
  final int maxOrderQty;
  final int companyValueProfitMultipleBps;
  final int loanLimitNetAssetBps;
  final int loanLimitProfitMultipleBps;

  /// Kuruluş kredisi tabanı: net varlık ve kâr yokken de tanınan asgari kredi tabanı (kuruş).
  final int startupLoanLimitKurus;
  final int creditScoreStart;
  final int creditScoreMin;
  final int creditScoreMax;
  final int loanMinKurus;
  final int loanStepKurus;
  final int latePenaltyAnnualBps;
  final int depositMinKurus;
  final int depositStepKurus;
  final List<int> loanTermsMonths;
  final List<int> depositTermsDays;
  final Map<int, int> depositTermBonusesBps;
  final int loanRateFloorBps;
  final int loanRateCeilBps;
  final int depositRateFloorBps;
  final int depositRateCeilBps;
  final int posCardBoostBps;
  final Map<String, List<int>> seasonProfiles;
}

class CategoryDef {
  const CategoryDef({required this.id, required this.name});
  final String id;
  final String name;
}

/// Ürün ve araç markası. `tier` ekonomi/standart/premium; `strength` 0–100
/// marka bilinirliği/prestijidir; marka duyarlı segmentlerin tercihini etkiler.
class BrandDef {
  BrandDef.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        name = j['name'] as String,
        sector = j['sector'] as String? ?? '',
        tier = j['tier'] as String? ?? 'standart',
        strength = _i(j, 'strength', 50),
        colorHex = (j['colorHex'] as String? ?? '2F6FB0').replaceAll('#', '');

  final String id;
  final String name;
  final String sector;
  final String tier;
  final int strength;
  final String colorHex;
}

class ProductDef {
  ProductDef.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        name = j['name'] as String,
        brandId = j['brandId'] as String?,
        categoryId = j['categoryId'] as String,
        quality = _i(j, 'quality'),
        baseWholesaleKurus = _i(j, 'baseWholesaleKurus'),
        baseRetailKurus = _i(j, 'baseRetailKurus'),
        appealBps = _i(j, 'appealBps'),
        defaultMinStock = _i(j, 'defaultMinStock'),
        caseSize = _i(j, 'caseSize', 1),
        seasonProfile = j['seasonProfile'] as String,
        imageAsset = j['imageAsset'] as String?;

  final String id;
  final String name;

  /// Ürünün markası (brands.json); markasız ürünlerde null.
  final String? brandId;

  final String categoryId;
  final int quality;
  final int baseWholesaleKurus;
  final int baseRetailKurus;
  final int appealBps;
  final int defaultMinStock;

  /// Bir koli/kolideki ürün adedi. Koli ile sipariş bu katın adet karşılığıdır.
  final int caseSize;
  final String seasonProfile;

  /// Ürünün pixel görseli (assets/images altındaki göreli yol); yoksa kategori ikonu kullanılır.
  final String? imageAsset;
}

class SupplierDef {
  const SupplierDef({required this.id, required this.name, required this.description, this.logoAsset});
  final String id;
  final String name;
  final String description;
  final String? logoAsset;
}

class SupplierOfferDef {
  const SupplierOfferDef({
    required this.id,
    required this.supplierId,
    required this.supplierName,
    required this.productId,
    required this.baseUnitPriceKurus,
    required this.leadTimeDays,
    required this.minOrderQty,
  });
  final String id;
  final String supplierId;
  final String supplierName;
  final String productId;
  final int baseUnitPriceKurus;
  final int leadTimeDays;
  final int minOrderQty;
}

class SegmentDef {
  SegmentDef.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        name = j['name'] as String,
        description = j['description'] as String,
        shareBps = _i(j, 'shareBps'),
        priceSensitivityBps = _i(j, 'priceSensitivityBps'),
        qualitySensitivityBps = _i(j, 'qualitySensitivityBps'),
        brandSensitivityBps = _i(j, 'brandSensitivityBps'),
        loyaltyWeightBps = _i(j, 'loyaltyWeightBps'),
        basketUnitsMicros = _i(j, 'basketUnitsMicros'),
        baseConversionBps = _i(j, 'baseConversionBps'),
        categoryWeightsBps = (j['categoryWeightsBps'] as Map).map(
          (k, v) => MapEntry(k as String, (v as num).round()),
        ),
        satisfactionWeightsBps = (j['satisfactionWeightsBps'] as Map).map(
          (k, v) => MapEntry(k as String, (v as num).round()),
        ),
        cardShareBps = _i(j, 'cardShareBps', 0);

  final String id;
  final String name;
  final String description;
  final int shareBps;
  final int cardShareBps;
  final int priceSensitivityBps;
  final int qualitySensitivityBps;
  final int brandSensitivityBps;
  final int loyaltyWeightBps;
  final int basketUnitsMicros;
  final int baseConversionBps;
  final Map<String, int> categoryWeightsBps;
  final Map<String, int> satisfactionWeightsBps;
}

class LocationDef {
  LocationDef.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        name = j['name'] as String,
        description = j['description'] as String,
        baseTraffic = _i(j, 'baseTraffic'),
        rentMultiplierBps = _i(j, 'rentMultiplierBps'),
        lat = (j['lat'] as num?)?.toDouble() ?? 40.99,
        lon = (j['lon'] as num?)?.toDouble() ?? 29.03;
  final String id;
  final String name;
  final String description;
  final int baseTraffic;
  final int rentMultiplierBps;

  /// Haritada gösterilecek konum koordinatı.
  final double lat;
  final double lon;
}

class PropertyDef {
  PropertyDef.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        name = j['name'] as String,
        type = j['type'] as String,
        locationId = j['locationId'] as String,
        description = j['description'] as String,
        sizeM2 = _i(j, 'sizeM2'),
        capacityUnits = _i(j, 'capacityUnits'),
        monthlyRentKurus = _i(j, 'monthlyRentKurus'),
        depositMonths = _i(j, 'depositMonths', 1),
        salePriceKurus = _i(j, 'salePriceKurus'),
        landlordName = j['landlordName'] as String? ?? 'Mülk Sahibi',
        imageAsset = j['imageAsset'] as String?;

  final String id;
  final String name;
  final String type;
  final String locationId;
  final String description;
  final int sizeM2;
  final int capacityUnits;
  final int monthlyRentKurus;
  final int depositMonths;

  /// 0 ise mülk satılık değildir.
  final int salePriceKurus;
  final String landlordName;
  final String? imageAsset;

  bool get isForSale => salePriceKurus > 0;
}

/// Günlük taze ekmek getiren yerel fırın. Ekmek normal tedarikçi siparişiyle alınmaz.
class BakeryConfig {
  BakeryConfig.fromJson(Map<String, dynamic> j)
      : name = j['name'] as String,
        productId = j['productId'] as String,
        dailyTargetStock = _i(j, 'dailyTargetStock'),
        unitPriceKurus = _i(j, 'unitPriceKurus'),
        creditLimitKurus = _i(j, 'creditLimitKurus');

  final String name;
  final String productId;
  final int dailyTargetStock;
  final int unitPriceKurus;

  /// Fırına borçlanılabilecek azami tutar; dolunca teslimat durur.
  final int creditLimitKurus;
}

class BankDef {
  BankDef.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        name = j['name'] as String,
        shortName = j['shortName'] as String,
        description = j['description'] as String,
        primaryColorHex = j['primaryColorHex'] as String,
        secondaryColorHex = j['secondaryColorHex'] as String,
        logoKey = j['logoKey'] as String,
        logoAsset = j['logoAsset'] as String?,
        depositSpreadBps = _i(j, 'depositSpreadBps'),
        loanSpreadBps = _i(j, 'loanSpreadBps'),
        loanMinScore = _i(j, 'loanMinScore'),
        loanLimitMultiplierBps = _i(j, 'loanLimitMultiplierBps'),
        largeLoanThresholdKurus = _i(j, 'largeLoanThresholdKurus'),
        largeLoanMinScore = _i(j, 'largeLoanMinScore'),
        relationshipRateDiscountBps = _i(j, 'relationshipRateDiscountBps'),
        posCommissionBps = _i(j, 'posCommissionBps'),
        posMonthlyFeeKurus = _i(j, 'posMonthlyFeeKurus'),
        posSettlementDays = _i(j, 'posSettlementDays'),
        transferFeeKurus = _i(j, 'transferFeeKurus');

  final String id;
  final String name;
  final String shortName;
  final String description;
  final String primaryColorHex;
  final String secondaryColorHex;
  final String logoKey;

  /// Banka logosu (assets/images altındaki göreli yol, ör. bankalar/bank_tarim.png).
  /// Tanımlıysa özgün vektör amblem yerine bu görsel kullanılır.
  final String? logoAsset;
  final int depositSpreadBps;
  final int loanSpreadBps;
  final int loanMinScore;
  final int loanLimitMultiplierBps;
  final int largeLoanThresholdKurus;
  final int largeLoanMinScore;
  final int relationshipRateDiscountBps;
  final int posCommissionBps;
  final int posMonthlyFeeKurus;
  final int posSettlementDays;
  final int transferFeeKurus;
}

/// Araç kataloğundaki bir model.
class CarDef {
  CarDef.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        name = j['name'] as String,
        brandId = j['brandId'] as String?,
        brand = j['brand'] as String? ?? '',
        segment = j['segment'] as String? ?? 'ekonomi',
        basePriceKurus = _i(j, 'basePriceKurus'),
        year = _i(j, 'year', 2024),
        fuel = j['fuel'] as String? ?? 'benzin',
        seats = _i(j, 'seats', 5),
        reliabilityBps = _i(j, 'reliabilityBps', 8000),
        maintenanceCostKurus = _i(j, 'maintenanceCostKurus'),
        iconKey = j['iconKey'] as String? ?? 'sedan';

  final String id;
  final String name;
  final String? brandId;

  /// Marka adı; `brandId` verilmişse brands.json'dan çözülür.
  final String brand;
  final String segment;
  final int basePriceKurus;
  final int year;
  final String fuel;
  final int seats;
  final int reliabilityBps;
  final int maintenanceCostKurus;
  final String iconKey;
}

class CarsConfig {
  CarsConfig({required this.galleryLicenseFeeKurus, required this.galleryWholesaleBps, required this.cars});

  final int galleryLicenseFeeKurus;
  final int galleryWholesaleBps;
  final List<CarDef> cars;

  factory CarsConfig.fromJson(Map<String, dynamic>? j, {Map<String, BrandDef> brands = const {}}) {
    if (j == null) return CarsConfig(galleryLicenseFeeKurus: 2500000, galleryWholesaleBps: 8500, cars: const []);
    return CarsConfig(
      galleryLicenseFeeKurus: _i(j, 'galleryLicenseFeeKurus', 2500000),
      galleryWholesaleBps: _i(j, 'galleryWholesaleBps', 8500),
      cars: ((j['cars'] as List?) ?? const []).map((e) {
        final m = Map<String, dynamic>.from(e as Map);
        final brandId = m['brandId'] as String?;
        if (brandId != null && brands[brandId] != null) {
          m['brand'] = brands[brandId]!.name;
        }
        return CarDef.fromJson(m);
      }).toList(),
    );
  }
}

/// NetWork. uygulamasındaki bir iş ilanı.
class JobDef {
  JobDef.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        title = j['title'] as String,
        employer = j['employer'] as String,
        sector = j['sector'] as String? ?? '',
        level = _i(j, 'level', 1),
        monthlySalaryKurus = _i(j, 'monthlySalaryKurus'),
        dailyBlocks = _i(j, 'dailyBlocks', 1),
        shiftMinutes = _i(j, 'shiftMinutes', 510),
        energyCost = _i(j, 'energyCost', 8),
        minExperienceDays = _i(j, 'minExperienceDays'),
        skillKey = j['skillKey'] as String? ?? 'genel',
        skillName = j['skillName'] as String? ?? 'Genel',
        minSkill = _i(j, 'minSkill'),
        description = j['description'] as String? ?? '',
        workplaceName = j['workplaceName'] as String? ?? (j['employer'] as String? ?? ''),
        workplaceLat = (j['workplaceLat'] as num?)?.toDouble() ?? 40.99,
        workplaceLon = (j['workplaceLon'] as num?)?.toDouble() ?? 29.03,
        workStartMinute = _i(j, 'workStartMinute', 9 * 60),
        workEndMinute = _i(j, 'workEndMinute', 18 * 60),
        overtimeEligible = j['overtimeEligible'] as bool? ?? false;

  final String id;
  final String title;
  final String employer;
  final String sector;
  final int level;
  final int monthlySalaryKurus;
  final int dailyBlocks;

  /// Günlük vardiya süresi (dakika); varsayılan 8 saat 30 dakika = 510.
  final int shiftMinutes;
  final int energyCost;
  final int minExperienceDays;
  final String skillKey;
  final String skillName;
  final int minSkill;
  final String description;

  /// İş yeri adı ve harita koordinatı (evden/işe ulaşım süresi için).
  final String workplaceName;
  final double workplaceLat;
  final double workplaceLon;

  /// Çalışma saatleri (gün içi dakika; 09:00 = 540).
  final int workStartMinute;
  final int workEndMinute;

  /// Bu işte ek mesai teklifi yapılabilir mi?
  final bool overtimeEligible;

  /// Ek mesai ücreti: normal saat ücretinin 1,5 katı (baz puan 15000).
  int overtimePayKurus(int raiseBps, int minutes) {
    if (minutes <= 0 || shiftMinutes <= 0) return 0;
    final normal = dailyWageWithRaiseBps(raiseBps) * minutes ~/ shiftMinutes;
    return (normal * 15000) ~/ 10000;
  }

  int get dailyWageKurus => monthlySalaryKurus ~/ 30;

  /// Vardiya süresinin okunaklı etiketi (ör. "8 saat 30 dk").
  String get shiftLabel {
    final h = shiftMinutes ~/ 60;
    final m = shiftMinutes % 60;
    return m == 0 ? '$h saat' : '$h saat $m dk';
  }

  /// Zam oranı (baz puan) uygulanmış aylık maaş.
  int monthlySalaryWithRaiseBps(int raiseBps) => (monthlySalaryKurus * (10000 + raiseBps)) ~/ 10000;

  /// Zam oranı uygulanmış günlük ücret.
  int dailyWageWithRaiseBps(int raiseBps) => monthlySalaryWithRaiseBps(raiseBps) ~/ 30;
}

/// Haritada satılık/kiralık oyun binası (OSM bina koordinatından türetilir).
class BuildingDef {
  BuildingDef.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        name = j['name'] as String,
        districtId = j['districtId'] as String? ?? '',
        districtName = j['districtName'] as String? ?? '',
        kind = j['kind'] as String? ?? 'ev',
        lat = (j['lat'] as num).toDouble(),
        lon = (j['lon'] as num).toDouble(),
        areaM2 = _i(j, 'areaM2'),
        priceKurus = _i(j, 'priceKurus'),
        monthlyRentKurus = _i(j, 'monthlyRentKurus'),
        forSale = j['forSale'] as bool? ?? true;

  final String id;
  final String name;
  final String districtId;
  final String districtName;
  final String kind;
  final double lat;
  final double lon;
  final int areaM2;
  final int priceKurus;
  final int monthlyRentKurus;
  final bool forSale;

  /// Kiralanabilir konutlarda aylık kira: tanımlı değilse fiyatın ~%2,5'i.
  int get effectiveMonthlyRentKurus {
    if (monthlyRentKurus > 0) return monthlyRentKurus;
    final raw = (priceKurus * 250 ~/ 10000);
    final rounded = ((raw + 999) ~/ 1000) * 1000;
    return rounded < 100000 ? 100000 : rounded;
  }
}

class CompetitorDef {
  CompetitorDef.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        name = j['name'] as String,
        qualityIndex = _i(j, 'qualityIndex'),
        priceIndexMicros = _i(j, 'priceIndexMicros');
  final String id;
  final String name;
  final int qualityIndex;
  final int priceIndexMicros;
}

class EventTemplate {
  const EventTemplate({required this.kind, required this.title, required this.body});
  final String kind;
  final String title;
  final String body;
}

class NpcDef {
  NpcDef.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        name = j['name'] as String,
        category = j['category'] as String,
        dialogueKind = j['dialogueKind'] as String,
        role = j['role'] as String,
        bio = j['bio'] as String,
        personality = ((j['personality'] as List?) ?? const []).cast<String>(),
        linkedId = j['linkedId'] as String?,
        firstName = j['firstName'] as String? ?? '',
        lastName = j['lastName'] as String? ?? '',
        phone = j['phone'] as String? ?? '',
        occupationGroup = j['occupationGroup'] as String? ?? '',
        brand = j['brand'] as String? ?? '',
        birthdayMonth = _i(j, 'birthdayMonth', 0),
        birthdayDay = _i(j, 'birthdayDay', 0),
        defaultTrust = _i(j, 'defaultTrust', 50),
        defaultRelationship = _i(j, 'defaultRelationship', 50),
        defaultLoyalty = _i(j, 'defaultLoyalty', 50);

  /// Excel'den üretilen evren NPC'si (tanımadığınız bir kişi; tanışınca
  /// sosyal duruma eklenir).
  NpcDef.universe({
    required this.id,
    required this.firstName,
    required this.lastName,
    required String occupation,
    required this.occupationGroup,
    required this.brand,
    required this.phone,
    required String story,
  })  : name = '$firstName $lastName'.trim(),
        category = 'tanidik',
        dialogueKind = 'tanidik',
        role = occupation,
        bio = story,
        personality = const [],
        linkedId = null,
        birthdayMonth = 0,
        birthdayDay = 0,
        defaultTrust = 40,
        defaultRelationship = 35,
        defaultLoyalty = 30;

  final String id;
  final String name;
  final String category;
  final String dialogueKind;
  final String role;
  final String bio;
  final List<String> personality;
  final String? linkedId;

  /// Excel evreninden gelenlerde ayrı ad/soyad, telefon, meslek grubu ve marka.
  final String firstName;
  final String lastName;
  final String phone;
  final String occupationGroup;
  final String brand;

  /// Doğum günü (ay 1–12, gün 1–31); 0 ise tanımlı değil.
  final int birthdayMonth;
  final int birthdayDay;
  final int defaultTrust;
  final int defaultRelationship;
  final int defaultLoyalty;

  bool get hasBirthday => birthdayMonth >= 1 && birthdayMonth <= 12 && birthdayDay >= 1 && birthdayDay <= 31;
}

class InitialEmployeeConfig {
  const InitialEmployeeConfig({required this.name, required this.age, required this.skill, required this.salaryKurus});
  final String name;
  final int age;
  final int skill;
  final int salaryKurus;
}

class SeedMessageConfig {
  const SeedMessageConfig({required this.category, required this.severity, required this.title, required this.body, required this.target});
  final String category;
  final String severity;
  final String title;
  final String body;
  final String target;
}

class NewGameConfig {
  NewGameConfig.fromJson(Map<String, dynamic> j)
      : companyName = j['companyName'] as String,
        storeName = j['storeName'] as String,
        locationId = j['locationId'] as String,
        propertyId = j['propertyId'] as String? ?? '',
        startingCashKurus = _i(j, 'startingCashKurus'),
        capacityUnits = _i(j, 'capacityUnits'),
        startYear = _i(j['startDate'] as Map<String, dynamic>, 'year'),
        startMonth = _i(j['startDate'] as Map<String, dynamic>, 'month'),
        startDay = _i(j['startDate'] as Map<String, dynamic>, 'day'),
        initialEmployee = InitialEmployeeConfig(
          name: (j['initialEmployee'] as Map<String, dynamic>)['name'] as String,
          age: _i(j['initialEmployee'] as Map<String, dynamic>, 'age'),
          skill: _i(j['initialEmployee'] as Map<String, dynamic>, 'skill'),
          salaryKurus: _i(j['initialEmployee'] as Map<String, dynamic>, 'salaryKurus'),
        ),
        messages = (j['messages'] as List).map((e) {
          final m = Map<String, dynamic>.from(e as Map);
          return SeedMessageConfig(
            category: m['category'] as String,
            severity: m['severity'] as String,
            title: m['title'] as String,
            body: m['body'] as String,
            target: m['target'] as String,
          );
        }).toList();

  final String companyName;
  final String storeName;
  final String locationId;
  final String propertyId;
  final int startingCashKurus;
  final int capacityUnits;
  final int startYear;
  final int startMonth;
  final int startDay;
  final InitialEmployeeConfig initialEmployee;
  final List<SeedMessageConfig> messages;
}

class StockDef {
  StockDef.fromJson(Map<String, dynamic> j)
      : symbol = j['symbol'] as String,
        name = j['name'] as String,
        sector = j['sector'] as String? ?? '',
        description = j['description'] as String? ?? '',
        basePriceKurus = _i(j, 'basePriceKurus'),
        dividendYieldBps = _i(j, 'dividendYieldBps', 0),
        news = ((j['news'] as List?) ?? const []).map((e) => e.toString()).toList();

  final String symbol;
  final String name;
  final String sector;
  final String description;
  final int basePriceKurus;

  /// Yıllık temettü verimi (baz puan); 30 günde bir taban fiyat üzerinden ödenir.
  final int dividendYieldBps;

  /// Şirket haberleri (Borsa uygulamasında dönüşümlü gösterilir).
  final List<String> news;
}

class GameContent {
  GameContent({
    required this.balance,
    required this.categories,
    required this.products,
    List<BrandDef>? brands,
    required this.suppliers,
    required this.offers,
    required this.segments,
    required this.locations,
    required this.properties,
    required this.bakery,
    required this.banks,
    required this.competitors,
    required this.shocks,
    required this.names,
    required this.newGame,
    required this.npcs,
    required this.cars,
    List<NpcDef>? universeNpcs,
    List<JobDef>? jobs,
    List<BuildingDef>? buildings,
    List<StockDef>? stocks,
  })  : universeNpcs = universeNpcs ?? const [],
        universeById = {for (final n in (universeNpcs ?? const <NpcDef>[])) n.id: n},
        brands = brands ?? const [],
        stocks = stocks ?? [],
        jobs = jobs ?? [],
        buildings = buildings ?? [],
        brandsById = {for (final b in (brands ?? const <BrandDef>[])) b.id: b},
        stocksBySymbol = {for (final s in (stocks ?? const <StockDef>[])) s.symbol: s},
        carsById = {for (final c in cars.cars) c.id: c},
        jobsById = {for (final j in (jobs ?? const <JobDef>[])) j.id: j},
        buildingsById = {for (final b in (buildings ?? const <BuildingDef>[])) b.id: b},
        categoriesById = {for (final c in categories) c.id: c},
        productsById = {for (final p in products) p.id: p},
        suppliersById = {for (final s in suppliers) s.id: s},
        offersById = {for (final o in offers) o.id: o},
        segmentsById = {for (final s in segments) s.id: s},
        locationsById = {for (final l in locations) l.id: l},
        propertiesById = {for (final p in properties) p.id: p},
        banksById = {for (final b in banks) b.id: b},
        shocksByKind = {for (final s in shocks) s.kind: s},
        npcsById = {for (final n in npcs) n.id: n},
        offersByProduct = _groupOffers(offers);

  final BalanceConfig balance;
  final List<CategoryDef> categories;
  final List<ProductDef> products;
  final List<BrandDef> brands;
  final List<SupplierDef> suppliers;
  final List<SupplierOfferDef> offers;
  final List<SegmentDef> segments;
  final List<LocationDef> locations;
  final List<PropertyDef> properties;
  final BakeryConfig bakery;
  final List<BankDef> banks;
  final List<CompetitorDef> competitors;
  final List<EventTemplate> shocks;
  final List<String> names;
  final NewGameConfig newGame;
  final List<NpcDef> npcs;

  /// Excel'den yüklenen 5000 kişilik NPC evreni (başta hiçbiriyle tanışık değiliz).
  final List<NpcDef> universeNpcs;
  final Map<String, NpcDef> universeById;
  final CarsConfig cars;
  final List<JobDef> jobs;
  final List<BuildingDef> buildings;
  final List<StockDef> stocks;
  final Map<String, StockDef> stocksBySymbol;

  final Map<String, CategoryDef> categoriesById;
  final Map<String, ProductDef> productsById;
  final Map<String, BrandDef> brandsById;
  final Map<String, SupplierDef> suppliersById;
  final Map<String, SupplierOfferDef> offersById;
  final Map<String, SegmentDef> segmentsById;
  final Map<String, LocationDef> locationsById;
  final Map<String, PropertyDef> propertiesById;
  final Map<String, BankDef> banksById;
  final Map<String, EventTemplate> shocksByKind;
  final Map<String, NpcDef> npcsById;
  final Map<String, CarDef> carsById;
  final Map<String, JobDef> jobsById;
  final Map<String, BuildingDef> buildingsById;
  final Map<String, List<SupplierOfferDef>> offersByProduct;

  static Map<String, List<SupplierOfferDef>> _groupOffers(List<SupplierOfferDef> offers) {
    final result = <String, List<SupplierOfferDef>>{};
    for (final o in offers) {
      result.putIfAbsent(o.productId, () => []).add(o);
    }
    for (final list in result.values) {
      list.sort((a, b) => a.baseUnitPriceKurus.compareTo(b.baseUnitPriceKurus));
    }
    return result;
  }

  ProductDef product(String id) => productsById[id]!;
  CategoryDef category(String id) => categoriesById[id]!;
  SegmentDef segment(String id) => segmentsById[id]!;
  SupplierDef supplier(String id) => suppliersById[id]!;
  SupplierOfferDef offer(String id) => offersById[id]!;
  BankDef bank(String id) => banksById[id]!;
  NpcDef npc(String id) => npcsById[id]!;

  /// Çekirdek NPC'ler veya Excel evreninden NPC arar.
  NpcDef? npcOrUniverse(String id) => npcsById[id] ?? universeById[id];
  CarDef car(String id) => carsById[id]!;
  JobDef job(String id) => jobsById[id]!;
  LocationDef location(String id) => locationsById[id]!;
  PropertyDef property(String id) => propertiesById[id]!;

  String categoryName(String id) => categoriesById[id]?.name ?? id;

  BrandDef? brandFor(ProductDef product) => product.brandId == null ? null : brandsById[product.brandId!];
  String brandName(String? id) => id == null ? '' : (brandsById[id]?.name ?? '');

  /// Marka adıyla birlikte ürün adı (ör. "Günay Süt 1 L"); markasızsa ürün adı.
  String productName(String id) {
    final product = productsById[id];
    if (product == null) return id;
    final brand = brandFor(product);
    return brand == null ? product.name : '${brand.name} ${product.name}';
  }
  String supplierName(String id) => suppliersById[id]?.name ?? id;
  String segmentName(String id) => segmentsById[id]?.name ?? id;
  String bankName(String id) => banksById[id]?.name ?? id;

  List<int> seasonFor(ProductDef product) {
    final profile = balance.seasonProfiles[product.seasonProfile] ?? balance.seasonProfiles['stable']!;
    return profile.length == 12 ? profile : List<int>.filled(12, 1000000);
  }

  void validate() {
    if (products.isEmpty) throw const FormatException('Ürün kataloğu boş.');
    if (segments.isEmpty) throw const FormatException('Müşteri segmenti tanımlı değil.');
    for (final b in brands) {
      if (b.id.isEmpty || b.name.trim().isEmpty) {
        throw FormatException('Marka tanımı geçersiz: ${b.id}');
      }
      if (b.strength < 0 || b.strength > 100) {
        throw FormatException('Marka gücü 0–100 olmalı: ${b.id}');
      }
    }
    for (final p in products) {
      if (!categoriesById.containsKey(p.categoryId)) {
        throw FormatException('Ürün kategorisi bulunamadı: ${p.id} -> ${p.categoryId}');
      }
      if (p.brandId != null && !brandsById.containsKey(p.brandId)) {
        throw FormatException('Ürün markası bulunamadı: ${p.id} -> ${p.brandId}');
      }
      if (p.caseSize < 1) {
        throw FormatException('Koli adedi geçersiz: ${p.id}');
      }
      if (!balance.seasonProfiles.containsKey(p.seasonProfile)) {
        throw FormatException('Mevsim profili bulunamadı: ${p.id} -> ${p.seasonProfile}');
      }
      final isBakeryProduct = p.id == bakery.productId;
      if (!isBakeryProduct && (offersByProduct[p.id] ?? const []).isEmpty) {
        throw FormatException('Ürün için tedarikçi teklifi yok: ${p.id}');
      }
      if (isBakeryProduct && (offersByProduct[p.id] ?? const []).isNotEmpty) {
        throw FormatException('Fırın ürünü tedarikçi tekliflerinde yer almamalı: ${p.id}');
      }
    }
    if (!productsById.containsKey(bakery.productId)) {
      throw FormatException('Fırın ürünü bulunamadı: ${bakery.productId}');
    }
    if (bakery.dailyTargetStock <= 0 || bakery.unitPriceKurus <= 0 || bakery.creditLimitKurus <= 0) {
      throw const FormatException('Fırın ayarları geçersiz.');
    }
    for (final p in properties) {
      if (!locationsById.containsKey(p.locationId)) {
        throw FormatException('Mülk konumu bulunamadı: ${p.id} -> ${p.locationId}');
      }
      if (p.capacityUnits <= 0 || p.monthlyRentKurus < 0) {
        throw FormatException('Mülk tanımı geçersiz: ${p.id}');
      }
    }
    if (properties.isEmpty) throw const FormatException('Mülk ilanı tanımlı değil.');
    for (final car in cars.cars) {
      if (car.brandId != null && !brandsById.containsKey(car.brandId)) {
        throw FormatException('Araç markası bulunamadı: ${car.id} -> ${car.brandId}');
      }
      if (car.basePriceKurus <= 0 || car.maintenanceCostKurus < 0) {
        throw FormatException('Araç tanımı geçersiz: ${car.id}');
      }
      if (car.reliabilityBps < 0 || car.reliabilityBps > 10000) {
        throw FormatException('Araç güvenilirlik puanı geçersiz: ${car.id}');
      }
    }
    if (newGame.propertyId.isNotEmpty && !propertiesById.containsKey(newGame.propertyId)) {
      throw FormatException('Başlangıç dükkânı bulunamadı: ${newGame.propertyId}');
    }
    if (!locationsById.containsKey(newGame.locationId)) {
      throw FormatException('Başlangıç konumu bulunamadı: ${newGame.locationId}');
    }
    for (final s in segments) {
      final total = s.categoryWeightsBps.values.fold<int>(0, (a, b) => a + b);
      if (total <= 0) throw FormatException('Segment kategori ağırlıkları geçersiz: ${s.id}');
    }
  }

  /// Düz JSON haritalarından içerik üretir. Dosya okuma data katmanındadır.
  factory GameContent.fromMaps({
    required Map<String, dynamic> balance,
    required Map<String, dynamic> categories,
    required Map<String, dynamic> products,
    required Map<String, dynamic> suppliers,
    required Map<String, dynamic> offerGroups,
    required Map<String, dynamic> segments,
    required Map<String, dynamic> locations,
    required Map<String, dynamic> properties,
    required Map<String, dynamic> bakery,
    required Map<String, dynamic> competitors,
    required Map<String, dynamic> banks,
    required Map<String, dynamic> events,
    required Map<String, dynamic> names,
    required Map<String, dynamic> newGame,
    required Map<String, dynamic> npcs,
    Map<String, dynamic>? brands,
    Map<String, dynamic>? stocks,
    Map<String, dynamic>? cars,
    Map<String, dynamic>? jobs,
    Map<String, dynamic>? buildings,
    List<NpcDef>? universeNpcs,
  }) {
    final balanceConfig = BalanceConfig.fromJson(balance);
    final bakeryConfig = BakeryConfig.fromJson(bakery);
    final categoryList = (categories['categories'] as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .map((m) => CategoryDef(id: m['id'] as String, name: m['name'] as String))
        .toList();
    final productList = (products['products'] as List)
        .map((e) => ProductDef.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final brandList = ((brands?['brands'] as List?) ?? const [])
        .map((e) => BrandDef.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final brandMap = {for (final b in brandList) b.id: b};
    final supplierList = (suppliers['suppliers'] as List).map((e) {
      final m = Map<String, dynamic>.from(e as Map);
      return SupplierDef(
        id: m['id'] as String,
        name: m['name'] as String,
        description: m['description'] as String,
        logoAsset: m['logoAsset'] as String?,
      );
    }).toList();
    final supplierNames = {for (final s in supplierList) s.id: s.name};

    final expandedOffers = <SupplierOfferDef>[];
    for (final raw in offerGroups['offerGroups'] as List) {
      final g = Map<String, dynamic>.from(raw as Map);
      final groupId = g['id'] as String;
      final supplierId = g['supplierId'] as String;
      final factorBps = _i(g, 'priceFactorBps');
      final lead = _i(g, 'leadTimeDays');
      final minQty = _i(g, 'minOrderQty');
      final targets = (g['productIds'] as List).cast<String>();
      for (final p in productList) {
        if (p.id == bakeryConfig.productId) continue;
        final matches = targets.contains('*') || targets.contains(p.categoryId);
        if (!matches) continue;
        final basePrice = ((p.baseWholesaleKurus * factorBps) / 10000).round();
        expandedOffers.add(SupplierOfferDef(
          id: '${groupId}_${p.id}',
          supplierId: supplierId,
          supplierName: supplierNames[supplierId] ?? supplierId,
          productId: p.id,
          baseUnitPriceKurus: basePrice,
          leadTimeDays: lead,
          minOrderQty: minQty,
        ));
      }
    }

    final segmentList = (segments['segments'] as List)
        .map((e) => SegmentDef.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final locationList = (locations['locations'] as List)
        .map((e) => LocationDef.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final propertyList = (properties['properties'] as List)
        .map((e) => PropertyDef.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final bankList = (banks['banks'] as List)
        .map((e) => BankDef.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final competitorList = (competitors['competitors'] as List)
        .map((e) => CompetitorDef.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final shockList = (events['shocks'] as List).map((e) {
      final m = Map<String, dynamic>.from(e as Map);
      return EventTemplate(kind: m['kind'] as String, title: m['title'] as String, body: m['body'] as String);
    }).toList();
    final nameList = (names['names'] as List).cast<String>();
    final newGameConfig = NewGameConfig.fromJson(newGame);
    final npcList = (npcs['npcs'] as List)
        .map((e) => NpcDef.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final stockList = ((stocks?['stocks'] as List?) ?? const [])
        .map((e) => StockDef.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final jobList = ((jobs?['jobs'] as List?) ?? const [])
        .map((e) => JobDef.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final buildingList = ((buildings?['buildings'] as List?) ?? const [])
        .map((e) => BuildingDef.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();

    final content = GameContent(
      balance: balanceConfig,
      categories: categoryList,
      products: productList,
      brands: brandList,
      suppliers: supplierList,
      offers: expandedOffers,
      segments: segmentList,
      locations: locationList,
      properties: propertyList,
      bakery: bakeryConfig,
      banks: bankList,
      competitors: competitorList,
      shocks: shockList,
      names: nameList,
      newGame: newGameConfig,
      npcs: npcList,
      cars: CarsConfig.fromJson(cars, brands: brandMap),
      jobs: jobList,
      buildings: buildingList,
      stocks: stockList,
      universeNpcs: universeNpcs,
    );
    content.validate();
    return content;
  }
}
