import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/core/game_exception.dart';
import 'package:is_simulasyonu/domain/commands/message_action_commands.dart';
import 'package:is_simulasyonu/domain/commands/vehicle_commands.dart';
import 'package:is_simulasyonu/domain/content/content_models.dart';
import 'package:is_simulasyonu/domain/engine/social_engine.dart';
import 'package:is_simulasyonu/domain/entities/finance.dart';
import 'package:is_simulasyonu/domain/finance/ledger.dart';
import 'package:is_simulasyonu/domain/social/dialogue_engine.dart';
import 'package:is_simulasyonu/domain/vehicles/vehicle_math.dart';

import '../test_helpers.dart';

void main() {
  late GameContent content;
  setUpAll(() => content = loadTestContent());

  test('araç kataloğu dolu ve galeri ayarları geçerli', () {
    expect(content.cars.cars.length, greaterThanOrEqualTo(15));
    expect(content.cars.galleryLicenseFeeKurus, greaterThan(0));
    expect(content.cars.galleryWholesaleBps, lessThan(10000));
    expect(content.carsById['car_kivilcim']!.basePriceKurus, greaterThan(0));
  });

  test('sıfır araç alınır, satılır ve defter dengelenir', () {
    final start = fundedTestGame(content).deepCopy();
    final price = VehicleMath.newCarPrice(content.car('car_kivilcim'), start);
    final bought = VehicleCommands.buyNewCar(base: start, content: content, carId: 'car_kivilcim').state;
    expect(bought.vehicles.personal, hasLength(1));
    expect(bought.finance.balance(Accounts.vehicles), price);
    expect(bought.finance.balance(Accounts.cash), start.finance.balance(Accounts.cash) - price);
    expect(bought.vehicles.personal.single.condition, 100);
    expect(() => LedgerMath.assertBalanced(bought), returnsNormally);

    final vehicle = bought.vehicles.personal.single;
    final sold = VehicleCommands.sellVehicle(base: bought, content: content, vehicleId: vehicle.id).state;
    expect(sold.vehicles.vehicles, isEmpty);
    expect(sold.finance.balance(Accounts.vehicles), 0);
    expect(() => LedgerMath.assertBalanced(sold), returnsNormally);
  });

  test('ikinci el ilan alınır; aynı gün aynı ilan tekrar alınamaz', () {
    final start = fundedTestGame(content).deepCopy();
    final listing = VehicleMath.usedListingFor(content: content, state: start, def: content.car('car_fiyat'));
    final bought = VehicleCommands.buyUsedCar(base: start, content: content, carId: 'car_fiyat').state;
    final vehicle = bought.vehicles.personal.single;
    expect(vehicle.condition, listing.condition);
    expect(vehicle.mileageKm, listing.mileageKm);
    expect(vehicle.purchasePriceKurus, listing.priceKurus);
    expect(() => LedgerMath.assertBalanced(bought), returnsNormally);

    final resale = VehicleMath.marketValue(vehicle, content.car('car_fiyat'), bought);
    expect(resale, lessThanOrEqualTo(listing.priceKurus));

    expect(
      () => VehicleCommands.buyUsedCar(base: bought, content: content, carId: 'car_fiyat'),
      throwsA(isA<GameException>()),
    );
  });

  test('galeri kurulur, toptan araç alınır ve satışa çıkarılır', () {
    final start = fundedTestGame(content).deepCopy();
    final opened = VehicleCommands.openGallery(base: start, content: content).state;
    expect(opened.vehicles.galleryOpen, isTrue);
    expect(opened.finance.balance(Accounts.other), content.cars.galleryLicenseFeeKurus);
    expect(() => LedgerMath.assertBalanced(opened), returnsNormally);

    final retail = VehicleMath.newCarPrice(content.car('car_kivilcim'), opened);
    final wholesale = VehicleMath.wholesalePrice(content.car('car_kivilcim'), opened, content.cars);
    expect(wholesale, lessThan(retail));

    final stocked = VehicleCommands.buyNewCar(
      base: opened,
      content: content,
      carId: 'car_kivilcim',
      forGallery: true,
    ).state;
    expect(stocked.vehicles.gallery, hasLength(1));
    final galleryVehicle = stocked.vehicles.gallery.single;
    expect(galleryVehicle.purchasePriceKurus, wholesale);

    final listed = VehicleCommands.listGalleryVehicle(base: stocked, content: content, vehicleId: galleryVehicle.id).state;
    final listedVehicle = listed.vehicles.gallery.single;
    expect(listedVehicle.listedForSale, isTrue);
    expect(listedVehicle.listedPriceKurus, greaterThan(wholesale));
    expect(() => LedgerMath.assertBalanced(listed), returnsNormally);
  });

  test('bakım ve arıza onarımı aracı iyileştirir; usta ile mesajlaşma çalışır', () {
    final start = fundedTestGame(content).deepCopy();
    var state = VehicleCommands.buyNewCar(base: start, content: content, carId: 'car_kivilcim').state;
    final vehicle = state.vehicles.personal.single;
    state.vehicles.vehicles.first
      ..condition = 20
      ..status = 'arizali';
    // state içindeki araç kopyasını değiştirdik; komut güncel durumu kullanır.
    final cost = VehicleMath.serviceCost(state.vehicles.vehicles.first, content.car('car_kivilcim'), state);
    final cashBefore = state.finance.balance(Accounts.cash);
    final serviced = VehicleCommands.serviceVehicle(base: state, content: content).state;
    expect(serviced.vehicles.personal.single.condition, 100);
    expect(serviced.vehicles.personal.single.isBroken, isFalse);
    expect(serviced.finance.balance(Accounts.cash), cashBefore - cost);
    expect(() => LedgerMath.assertBalanced(serviced), returnsNormally);

    // WhatsApp'tan ustaya yazılan mesajla bakım yapılır.
    serviced.vehicles.vehicles.first.condition = 40;
    final chatState = serviced.deepCopy();
    final options = DialogueEngine.optionsFor(state: chatState, content: content, def: content.npc('npc_usta_mehmet'));
    expect(options.map((o) => o.id), containsAll(['durum', 'fiyat', 'tavsiye']));
    final statusOut = MessageActionCommands.sendChatText(
      base: chatState,
      content: content,
      npcId: 'npc_usta_mehmet',
      text: 'durum',
    );
    expect(statusOut.state.social.messages.last.text, contains(content.car('car_kivilcim').name));
    final fixed = MessageActionCommands.sendChatText(
      base: statusOut.state,
      content: content,
      npcId: 'npc_usta_mehmet',
      text: 'bakım yap',
    ).state;
    expect(fixed.vehicles.personal.single.condition, 100);
    expect(fixed.social.messages.last.text, contains('hazır'));
    expect(() => LedgerMath.assertBalanced(fixed), returnsNormally);
    expect(vehicle.id, isNotEmpty);
  });

  test('araç aşınır, arıza yapabilir ve usta bakım hatırlatır', () {
    var state = fundedTestGame(content).deepCopy();
    state.finance.accounts[Accounts.cash] = 50000000;
    state.finance.accounts[Accounts.capital] = -50000000;
    state = VehicleCommands.buyNewCar(base: state, content: content, carId: 'car_efsane').state;
    state.vehicles.vehicles.first
      ..condition = 12
      ..mileageKm = 120000;
    var broken = false;
    for (var i = 0; i < 25 && !broken; i++) {
      final out = runDays(content, state, 1);
      state = out.state;
      broken = state.vehicles.vehicles.isNotEmpty && state.vehicles.vehicles.first.isBroken;
    }
    expect(broken, isTrue, reason: 'Düşük kondisyonlu araç zamanla arıza yapmalı');
    expect(state.vehicles.vehicles.first.mileageKm, greaterThan(120000));
    expect(() => LedgerMath.assertBalanced(state), returnsNormally);

    state.social.npcs['npc_usta_mehmet']!.topicLastUsedAt.remove('auto:service_reminder');
    SocialEngine.run(state: state, content: content, targetDay: state.day + 1);
    final mechanic = state.social.npcs['npc_usta_mehmet']!;
    expect(mechanic.memories.any((m) => m.text == 'Aracın için bakım hatırlattı.'), isTrue);
    expect(state.social.messages.any((m) => m.npcId == 'npc_usta_mehmet' && m.proactive), isTrue);
  });

  test('galeri stoğundaki araç satışa çıkınca günlük simülasyonda satılabilir', () {
    var state = fundedTestGame(content).deepCopy();
    state.finance.accounts[Accounts.cash] = 50000000;
    state.finance.accounts[Accounts.capital] = -50000000;
    state = VehicleCommands.openGallery(base: state, content: content).state;
    state = VehicleCommands.buyNewCar(base: state, content: content, carId: 'car_simsek', forGallery: true).state;
    final vehicleId = state.vehicles.gallery.single.id;
    state = VehicleCommands.listGalleryVehicle(base: state, content: content, vehicleId: vehicleId).state;
    var sold = false;
    for (var i = 0; i < 30 && !sold; i++) {
      state = runDays(content, state, 1).state;
      sold = state.vehicles.gallery.isEmpty;
    }
    expect(sold, isTrue, reason: 'Satışa çıkarılan galeri aracı müşteri bulmalı');
    expect(state.vehicles.gallery, isEmpty);
    expect(() => LedgerMath.assertBalanced(state), returnsNormally);
  });
}
