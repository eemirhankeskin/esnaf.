import 'dart:math' as math;

import '../../core/game_exception.dart';
import '../../core/money.dart';
import '../content/content_models.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../entities/vehicles.dart';
import '../finance/ledger.dart';
import '../phone/phone_ops.dart';
import '../vehicles/vehicle_math.dart';
import 'command_outcome.dart';

/// Araç satın alma, satma, galeri işletme ve bakım/onarım komutları.
abstract final class VehicleCommands {
  static CommandOutcome openGallery({
    required GameState base,
    required GameContent content,
  }) {
    if (base.vehicles.galleryOpen) throw const GameException('Galerin zaten açık.');
    final fee = content.cars.galleryLicenseFeeKurus;
    if (fee <= 0) throw const GameException('Galeri kurulum ücreti tanımlı değil.');
    final state = nextRevisionState(base);
    final ledger = LedgerWriter(
      state,
      txDay: state.currentDayNumber,
      maxRecentTransactions: content.balance.maxRecentTransactions,
    );
    if (!ledger.canAfford(fee)) {
      throw GameException('Galeri kurmak için yeterli likit yok. Gereken: ${formatMoney(fee, whole: true)}.');
    }
    ledger.post('gallery_license', 'Oto galeri kurulum ve ruhsat gideri', (tx) {
      tx.debit(Accounts.other, fee);
      tx.credit(Accounts.cash, fee);
    });
    state.vehicles.galleryOpen = true;
    PhoneOps.pushNotification(
      state,
      appId: 'garage',
      title: 'Garaj',
      body: 'Oto galerin açıldı. Artık galeri stoğuna araç alıp satabilirsin.',
    );
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: List.unmodifiable(ledger.journal),
      message: 'Oto galeri açıldı. Hayırlı olsun!',
    );
  }

  static CommandOutcome buyNewCar({
    required GameState base,
    required GameContent content,
    required String carId,
    bool forGallery = false,
  }) {
    final def = content.carsById[carId];
    if (def == null) throw const GameException('Araç modeli bulunamadı.');
    if (forGallery && !base.vehicles.galleryOpen) {
      throw const GameException('Önce Garaj uygulamasından galerini kur.');
    }
    final state = nextRevisionState(base);
    final price = forGallery
        ? VehicleMath.wholesalePrice(def, state, content.cars)
        : VehicleMath.newCarPrice(def, state);
    final ledger = LedgerWriter(
      state,
      txDay: state.currentDayNumber,
      maxRecentTransactions: content.balance.maxRecentTransactions,
    );
    if (!ledger.canAfford(price)) {
      throw GameException('Yeterli likit yok. Gereken: ${formatMoney(price, whole: true)}.');
    }
    ledger.post('vehicle_purchase', '${def.name} satın alındı', (tx) {
      tx.debit(Accounts.vehicles, price);
      tx.credit(Accounts.cash, price);
    });
    final plate = VehicleMath.plateFor(state, state.vehicles.vehicles.length + 1);
    final vehicle = Vehicle(
      id: state.allocateId('car'),
      carId: def.id,
      name: def.name,
      plate: plate,
      owner: forGallery ? 'gallery' : 'personal',
      condition: 100,
      mileageKm: 0,
      purchasePriceKurus: price,
      purchaseDay: state.currentDayNumber,
    );
    state.vehicles.vehicles.add(vehicle);
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: List.unmodifiable(ledger.journal),
      message: '${def.name} garaja eklendi (${vehicle.plate}).',
    );
  }

  static CommandOutcome buyUsedCar({
    required GameState base,
    required GameContent content,
    required String carId,
  }) {
    final def = content.carsById[carId];
    if (def == null) throw const GameException('Araç modeli bulunamadı.');
    final listing = VehicleMath.usedListingFor(content: content, state: base, def: def);
    if (base.vehicles.soldUsedKeys.contains(listing.key)) {
      throw const GameException('Bu ikinci el ilan bugün zaten satıldı.');
    }
    final state = nextRevisionState(base);
    final ledger = LedgerWriter(
      state,
      txDay: state.currentDayNumber,
      maxRecentTransactions: content.balance.maxRecentTransactions,
    );
    if (!ledger.canAfford(listing.priceKurus)) {
      throw GameException('Yeterli likit yok. Gereken: ${formatMoney(listing.priceKurus, whole: true)}.');
    }
    ledger.post('vehicle_purchase', '${def.name} ikinci el satın alındı', (tx) {
      tx.debit(Accounts.vehicles, listing.priceKurus);
      tx.credit(Accounts.cash, listing.priceKurus);
    });
    final plate = VehicleMath.plateFor(state, state.vehicles.vehicles.length + 1);
    final vehicle = Vehicle(
      id: state.allocateId('car'),
      carId: def.id,
      name: def.name,
      plate: plate,
      owner: 'personal',
      condition: listing.condition,
      mileageKm: listing.mileageKm,
      purchasePriceKurus: listing.priceKurus,
      purchaseDay: state.currentDayNumber - listing.ageDays,
      status: listing.condition < 35 ? 'arizali' : 'iyi',
    );
    state.vehicles.vehicles.add(vehicle);
    state.vehicles.soldUsedKeys.add(listing.key);
    if (state.vehicles.soldUsedKeys.length > 80) {
      state.vehicles.soldUsedKeys.removeRange(0, state.vehicles.soldUsedKeys.length - 80);
    }
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: List.unmodifiable(ledger.journal),
      message: '${def.name} ikinci el alındı (${vehicle.plate}).',
    );
  }

  static CommandOutcome sellVehicle({
    required GameState base,
    required GameContent content,
    required String vehicleId,
  }) {
    final index = base.vehicles.vehicles.indexWhere((v) => v.id == vehicleId);
    if (index < 0) throw const GameException('Araç bulunamadı.');
    final source = base.vehicles.vehicles[index];
    if (!source.isPersonal) {
      throw const GameException('Galeri stoğundaki araç satışa çıkarılarak müşteriye satılır.');
    }
    final def = content.carsById[source.carId];
    if (def == null) throw const GameException('Araç modeli bulunamadı.');
    final state = nextRevisionState(base);
    final vehicle = state.vehicles.vehicles.firstWhere((v) => v.id == vehicleId);
    final price = VehicleMath.marketValue(vehicle, def, state);
    final gain = price - vehicle.purchasePriceKurus;
    final ledger = LedgerWriter(
      state,
      txDay: state.currentDayNumber,
      maxRecentTransactions: content.balance.maxRecentTransactions,
    );
    ledger.post('vehicle_sale', '${vehicle.name} satıldı', (tx) {
      tx.debit(Accounts.cash, price);
      tx.credit(Accounts.vehicles, vehicle.purchasePriceKurus);
      if (gain >= 0) {
        tx.credit(Accounts.investmentGain, gain);
      } else {
        tx.debit(Accounts.investmentLoss, -gain);
      }
    });
    state.vehicles.vehicles.removeWhere((v) => v.id == vehicleId);
    PhoneOps.pushNotification(
      state,
      appId: 'garage',
      title: 'Garaj',
      body: '${vehicle.name} ${formatMoney(price, whole: true)} fiyatla satıldı.',
    );
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: List.unmodifiable(ledger.journal),
      message: '${vehicle.name} ${formatMoney(price, whole: true)} fiyatla satıldı.',
    );
  }

  static CommandOutcome listGalleryVehicle({
    required GameState base,
    required GameContent content,
    required String vehicleId,
  }) {
    final source = base.vehicles.vehicles.where((v) => v.id == vehicleId).firstOrNull;
    if (source == null) throw const GameException('Araç bulunamadı.');
    if (!source.isGallery) throw const GameException('Bu araç galeri stoğunda değil.');
    if (source.isBroken) throw const GameException('Arızalı aracı önce tamir ettirmelisin.');
    final def = content.carsById[source.carId];
    if (def == null) throw const GameException('Araç modeli bulunamadı.');
    final state = nextRevisionState(base);
    final vehicle = state.vehicles.vehicles.firstWhere((v) => v.id == vehicleId);
    vehicle.listedForSale = true;
    vehicle.listedPriceKurus = VehicleMath.gallerySalePrice(vehicle, def, state);
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: const [],
      message: '${vehicle.name} ${formatMoney(vehicle.listedPriceKurus, whole: true)} fiyatla satışa çıkarıldı.',
    );
  }

  static CommandOutcome unlistGalleryVehicle({
    required GameState base,
    required GameContent content,
    required String vehicleId,
  }) {
    final source = base.vehicles.vehicles.where((v) => v.id == vehicleId).firstOrNull;
    if (source == null) throw const GameException('Araç bulunamadı.');
    final state = nextRevisionState(base);
    final vehicle = state.vehicles.vehicles.firstWhere((v) => v.id == vehicleId);
    vehicle.listedForSale = false;
    vehicle.listedPriceKurus = 0;
    LedgerMath.assertBalanced(state);
    return CommandOutcome(state: state, journal: const [], message: '${vehicle.name} ilandan kaldırıldı.');
  }

  /// Bakım veya arıza onarımı. [vehicleId] boşsa bakım bekleyen ilk araç seçilir.
  static CommandOutcome serviceVehicle({
    required GameState base,
    required GameContent content,
    String? vehicleId,
  }) {
    Vehicle? source;
    if (vehicleId != null) {
      source = base.vehicles.vehicles.where((v) => v.id == vehicleId).firstOrNull;
    } else {
      source = base.vehicles.vehicles
          .where((v) => v.isBroken || v.condition < 95)
          .firstOrNull;
      source ??= base.vehicles.vehicles.firstOrNull;
    }
    if (source == null) throw const GameException('Bakım yapılacak bir aracın yok.');
    final def = content.carsById[source.carId];
    if (def == null) throw const GameException('Araç modeli bulunamadı.');
    final state = nextRevisionState(base);
    final vehicle = state.vehicles.vehicles.firstWhere((v) => v.id == source!.id);
    final cost = VehicleMath.serviceCost(vehicle, def, state);
    final ledger = LedgerWriter(
      state,
      txDay: state.currentDayNumber,
      maxRecentTransactions: content.balance.maxRecentTransactions,
    );
    if (!ledger.canAfford(cost)) {
      throw GameException('Bakım için yeterli likit yok. Gereken: ${formatMoney(cost, whole: true)}.');
    }
    final wasBroken = vehicle.isBroken;
    ledger.post('vehicle_service', '${vehicle.name} bakım/onarım', (tx) {
      tx.debit(Accounts.other, cost);
      tx.credit(Accounts.cash, cost);
    });
    vehicle.condition = 100;
    vehicle.status = 'iyi';
    vehicle.lastServiceDay = state.currentDayNumber;
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: List.unmodifiable(ledger.journal),
      message: '${vehicle.name} ${wasBroken ? 'tamir edildi' : 'bakımdan geçti'}: ${formatMoney(cost, whole: true)}.',
    );
  }

  /// Test/UI için: aracın tahmini satış değeri.
  static int resaleValue(Vehicle vehicle, GameContent content, GameState state) {
    final def = content.carsById[vehicle.carId];
    if (def == null) return math.max(0, vehicle.purchasePriceKurus);
    return VehicleMath.marketValue(vehicle, def, state);
  }
}
