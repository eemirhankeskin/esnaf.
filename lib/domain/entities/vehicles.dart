int _vi(Map<String, dynamic> j, String k, [int fallback = 0]) => (j[k] as num?)?.round() ?? fallback;

/// Oyuncunun sahip olduğu bir araç: kişisel araç (`personal`) veya galeri stoğu (`gallery`).
class Vehicle {
  Vehicle({
    required this.id,
    required this.carId,
    required this.name,
    required this.plate,
    required this.owner,
    required this.condition,
    required this.mileageKm,
    required this.purchasePriceKurus,
    required this.purchaseDay,
    this.status = 'iyi',
    this.listedForSale = false,
    this.listedPriceKurus = 0,
    this.lastServiceDay = 0,
  });

  final String id;
  final String carId;
  final String name;
  final String plate;

  /// `personal` veya `gallery`.
  final String owner;
  int condition;
  int mileageKm;
  final int purchasePriceKurus;
  final int purchaseDay;

  /// `iyi` veya `arizali`.
  String status;
  bool listedForSale;
  int listedPriceKurus;
  int lastServiceDay;

  bool get isBroken => status == 'arizali';
  bool get isPersonal => owner == 'personal';
  bool get isGallery => owner == 'gallery';

  Map<String, dynamic> toJson() => {
        'id': id,
        'carId': carId,
        'name': name,
        'plate': plate,
        'owner': owner,
        'condition': condition,
        'mileageKm': mileageKm,
        'purchasePriceKurus': purchasePriceKurus,
        'purchaseDay': purchaseDay,
        'status': status,
        'listedForSale': listedForSale,
        'listedPriceKurus': listedPriceKurus,
        'lastServiceDay': lastServiceDay,
      };

  factory Vehicle.fromJson(Map<String, dynamic> j) => Vehicle(
        id: j['id'] as String,
        carId: j['carId'] as String,
        name: j['name'] as String? ?? j['carId'] as String,
        plate: j['plate'] as String? ?? '34 OTO 000',
        owner: j['owner'] as String? ?? 'personal',
        condition: _vi(j, 'condition', 100),
        mileageKm: _vi(j, 'mileageKm'),
        purchasePriceKurus: _vi(j, 'purchasePriceKurus'),
        purchaseDay: _vi(j, 'purchaseDay'),
        status: j['status'] as String? ?? 'iyi',
        listedForSale: j['listedForSale'] as bool? ?? false,
        listedPriceKurus: _vi(j, 'listedPriceKurus'),
        lastServiceDay: _vi(j, 'lastServiceDay'),
      );
}

/// Araç sahipliği, galeri işletmesi ve ikinci el pazarı durumu.
class VehiclesState {
  VehiclesState({
    this.galleryOpen = false,
    List<Vehicle>? vehicles,
    List<String>? soldUsedKeys,
  })  : vehicles = vehicles ?? [],
        soldUsedKeys = soldUsedKeys ?? [];

  factory VehiclesState.empty() => VehiclesState();

  bool galleryOpen;
  List<Vehicle> vehicles;
  List<String> soldUsedKeys;

  List<Vehicle> get personal => vehicles.where((v) => v.isPersonal).toList();
  List<Vehicle> get gallery => vehicles.where((v) => v.isGallery).toList();

  int get totalBookValue => vehicles.fold<int>(0, (sum, v) => sum + v.purchasePriceKurus);

  Map<String, dynamic> toJson() => {
        'galleryOpen': galleryOpen,
        'vehicles': vehicles.map((e) => e.toJson()).toList(),
        'soldUsedKeys': soldUsedKeys,
      };

  factory VehiclesState.fromJson(Map<String, dynamic>? j) {
    if (j == null) return VehiclesState.empty();
    return VehiclesState(
      galleryOpen: j['galleryOpen'] as bool? ?? false,
      vehicles: ((j['vehicles'] as List?) ?? const [])
          .map((e) => Vehicle.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      soldUsedKeys: ((j['soldUsedKeys'] as List?) ?? const []).cast<String>().toList(),
    );
  }
}
