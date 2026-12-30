import 'dart:math' as math;

import '../content/content_models.dart';
import '../entities/game_state.dart';
import '../entities/vehicles.dart';

/// İkinci el pazarında o gün satışta olan deterministik bir araç ilanı.
class UsedCarListing {
  const UsedCarListing({
    required this.key,
    required this.carId,
    required this.modelName,
    required this.year,
    required this.condition,
    required this.mileageKm,
    required this.priceKurus,
    required this.sellerName,
    required this.ageDays,
  });

  final String key;
  final String carId;
  final String modelName;
  final int year;
  final int condition;
  final int mileageKm;
  final int priceKurus;
  final String sellerName;
  final int ageDays;
}

/// Araç değerleme, bakım maliyeti, galeri fiyatları ve ikinci el ilanları.
abstract final class VehicleMath {
  static int _hash(String input) {
    var h = 0x811c9dc5;
    for (final c in input.codeUnits) {
      h ^= c;
      h = (h * 0x01000193) & 0x7fffffff;
    }
    return h;
  }

  static int _cpiAdjusted(int baseKurus, GameState state) =>
      (baseKurus * state.economy.cpiIndexMicros / 1000000).round();

  static int newCarPrice(CarDef def, GameState state) {
    final raw = _cpiAdjusted(def.basePriceKurus, state);
    return (raw ~/ 1000) * 1000;
  }

  static int wholesalePrice(CarDef def, GameState state, CarsConfig config) {
    final raw = newCarPrice(def, state) * config.galleryWholesaleBps ~/ 10000;
    return (raw ~/ 1000) * 1000;
  }

  static int marketValue(Vehicle vehicle, CarDef def, GameState state) {
    final base = newCarPrice(def, state);
    final conditionFactor = 4500 + vehicle.condition.clamp(0, 100) * 55;
    final ageDays = math.max(0, state.currentDayNumber - vehicle.purchaseDay);
    final mileageDep = math.min(4000, (vehicle.mileageKm ~/ 1000) * 15);
    final ageDep = math.min(2500, ageDays * 2);
    final remaining = math.max(2500, 10000 - mileageDep - ageDep);
    var value = base * conditionFactor ~/ 10000 * remaining ~/ 10000;
    if (vehicle.isBroken) value = value * 80 ~/ 100;
    return (value ~/ 1000) * 1000;
  }

  static int gallerySalePrice(Vehicle vehicle, CarDef def, GameState state) {
    final value = marketValue(vehicle, def, state) * 108 ~/ 100;
    return (value ~/ 1000) * 1000;
  }

  static int serviceCost(Vehicle vehicle, CarDef def, GameState state) {
    final base = _cpiAdjusted(def.maintenanceCostKurus, state);
    final cost = vehicle.isBroken ? base * 220 ~/ 100 : base;
    return (cost ~/ 1000) * 1000;
  }

  static String conditionLabel(Vehicle vehicle) {
    if (vehicle.isBroken) return 'Arızalı';
    if (vehicle.condition < 35) return 'Kötü';
    if (vehicle.condition < 60) return 'Bakım gerekli';
    if (vehicle.condition < 85) return 'İyi';
    return 'Çok iyi';
  }

  static String plateFor(GameState state, int sequence) {
    final h = _hash('${state.seed}:$sequence:${state.nextId}');
    const letters = 'ABCDEFGHJKLMNPRSTUVYZ';
    final l1 = letters[h % letters.length];
    final l2 = letters[(h ~/ 7) % letters.length];
    final l3 = letters[(h ~/ 13) % letters.length];
    final number = 100 + (h ~/ 17) % 900;
    return '34 $l1$l2$l3 $number';
  }

  /// O gün ikinci el pazarda satışta olan ilan (her model için bir ilan).
  static UsedCarListing usedListingFor({
    required GameContent content,
    required GameState state,
    required CarDef def,
  }) {
    final day = state.currentDayNumber;
    final h = _hash('used:${def.id}:$day');
    final condition = 55 + h % 36;
    final mileage = 20000 + (h ~/ 7) % 110000;
    final ageDays = 365 + (h ~/ 13) % 2200;
    final synthetic = Vehicle(
      id: 'used_${def.id}',
      carId: def.id,
      name: def.name,
      plate: '',
      owner: 'personal',
      condition: condition,
      mileageKm: mileage,
      purchasePriceKurus: def.basePriceKurus,
      purchaseDay: math.max(1, day - ageDays),
    );
    final price = marketValue(synthetic, def, state);
    final names = content.names;
    final seller = names.isEmpty ? 'Sahibinden' : names[h % names.length];
    return UsedCarListing(
      key: '${def.id}:$day',
      carId: def.id,
      modelName: def.name,
      year: def.year,
      condition: condition,
      mileageKm: mileage,
      priceKurus: price,
      sellerName: seller,
      ageDays: ageDays,
    );
  }
}
