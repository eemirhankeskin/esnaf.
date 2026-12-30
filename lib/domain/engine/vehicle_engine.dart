import 'dart:math' as math;

import '../../core/game_random.dart';
import '../../core/money.dart';
import '../content/content_models.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../entities/vehicles.dart';
import '../finance/ledger.dart';
import '../phone/phone_ops.dart';
import '../vehicles/vehicle_math.dart';
import 'message_sink.dart';

/// Araçların günlük bakım/aşınma, arıza ve galeri satış fazı (deterministik).
abstract final class VehicleEngine {
  static void run({
    required GameState state,
    required GameContent content,
    required int targetDay,
    required LedgerWriter ledger,
  }) {
    if (state.vehicles.vehicles.isEmpty) return;
    final rng = GameRandom(deriveSeed(state.seed, targetDay, RngStreams.vehicles));
    final sold = <String>[];
    for (final vehicle in List<Vehicle>.from(state.vehicles.vehicles)) {
      final def = content.carsById[vehicle.carId];
      if (def == null) continue;

      vehicle.mileageKm += vehicle.isGallery ? 2 : rng.range(8, 35);
      if (!vehicle.isBroken) {
        final wearChance = vehicle.isGallery ? 1500 : 4500;
        if (rng.chanceBps(wearChance)) {
          vehicle.condition = math.max(0, vehicle.condition - 1);
        }
        if (vehicle.condition < 35) {
          final breakChance = ((35 - vehicle.condition) * 25 + (10000 - def.reliabilityBps) ~/ 4).clamp(0, 8000);
          if (rng.chanceBps(breakChance)) {
            vehicle.status = 'arizali';
            pushMessage(
              state,
              maxInbox: content.balance.maxInbox,
              day: targetDay,
              category: 'genel',
              severity: 'warning',
              title: 'Araç arızası: ${vehicle.name}',
              body: '${vehicle.plate} plakalı ${vehicle.name} yolda kaldı. Garaj uygulamasından veya Usta Mehmet’e yazarak tamir ettirebilirsin.',
              target: 'garage',
            );
            PhoneOps.pushNotification(
              state,
              appId: 'garage',
              title: 'Garaj',
              body: '${vehicle.name} arıza yaptı; tamir gerekiyor.',
            );
          }
        } else if (vehicle.condition < 55) {
          emitOnce(
            state,
            currentDay: targetDay,
            maxInbox: content.balance.maxInbox,
            key: 'vehicle_service_${vehicle.id}',
            cooldownDays: 10,
            category: 'genel',
            severity: 'warning',
            title: 'Bakım zamanı: ${vehicle.name}',
            body: '${vehicle.plate} plakalı aracın kondisyonu %${vehicle.condition}. Ustaya bakım yaptırmanın zamanı geldi.',
            target: 'garage',
          );
        }
      }

      if (vehicle.isGallery && vehicle.listedForSale && !vehicle.isBroken && vehicle.condition >= 30) {
        final saleChance = vehicle.condition >= 60 ? 3200 : 2000;
        if (rng.chanceBps(saleChance)) {
          final price = vehicle.listedPriceKurus > 0
              ? vehicle.listedPriceKurus
              : VehicleMath.gallerySalePrice(vehicle, def, state);
          final gain = price - vehicle.purchasePriceKurus;
          ledger.post('vehicle_sale', 'Galeri satışı: ${vehicle.name}', (tx) {
            tx.debit(Accounts.cash, price);
            tx.credit(Accounts.vehicles, vehicle.purchasePriceKurus);
            if (gain >= 0) {
              tx.credit(Accounts.investmentGain, gain);
            } else {
              tx.debit(Accounts.investmentLoss, -gain);
            }
          }, relatedId: vehicle.id);
          sold.add(vehicle.id);
          pushMessage(
            state,
            maxInbox: content.balance.maxInbox,
            day: targetDay,
            category: 'finans',
            severity: 'success',
            title: 'Galeri satışı yapıldı',
            body: '${vehicle.name} (${vehicle.plate}) ${formatMoney(price, whole: true)} fiyatla satıldı. '
                'Kâr: ${formatMoney(gain, whole: true)}.',
            target: 'garage',
          );
          PhoneOps.pushNotification(
            state,
            appId: 'garage',
            title: 'Garaj',
            body: '${vehicle.name} ${formatMoney(price, whole: true)} fiyatla satıldı.',
          );
        }
      }
    }
    if (sold.isNotEmpty) {
      state.vehicles.vehicles.removeWhere((v) => sold.contains(v.id));
    }
  }
}
