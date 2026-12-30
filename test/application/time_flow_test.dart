import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/application/session/providers.dart';
import 'package:is_simulasyonu/domain/entities/game_time.dart';

import '../support/fakes.dart';

void main() {
  ProviderContainer makeContainer(MemoryGameRepository repo) => ProviderContainer(overrides: [
        gameRepositoryProvider.overrideWithValue(repo),
        contentRepositoryProvider.overrideWithValue(FakeContentRepository()),
      ]);

  Future<ProviderContainer> started({int seed = 42}) async {
    final repo = MemoryGameRepository(legacyHome: false);
    final container = makeContainer(repo);
    addTearDown(container.dispose);
    final controller = container.read(gameSessionProvider.notifier);
    final created = await controller.newGame(1, seed: seed);
    expect(created.ok, isTrue);
    return container;
  }

  test('controller: boşta zaman 1:1 ilerler (60 gerçek saniye = 1 oyun dakikası)', () async {
    final container = await started();
    final controller = container.read(gameSessionProvider.notifier);
    final start = container.read(gameSessionProvider).value!.state.time.absoluteGameMinutes;
    expect(start, 9 * 60);

    for (var i = 0; i < 60; i++) {
      controller.tickTime(const Duration(seconds: 1));
    }
    final session = container.read(gameSessionProvider).value!;
    expect(session.state.time.absoluteGameMinutes, start + 1);
    expect(session.state.timeLabel, '09:01');
  });

  test('controller: flushClock zamanı ve son senkron damgasını kaydeder', () async {
    final repo = MemoryGameRepository(legacyHome: false);
    final container = makeContainer(repo);
    addTearDown(container.dispose);
    final controller = container.read(gameSessionProvider.notifier);
    await controller.newGame(1, seed: 42);
    for (var i = 0; i < 60; i++) {
      controller.tickTime(const Duration(seconds: 1));
    }
    await controller.flushClock();
    final saved = repo.slots[1]!.state;
    expect(saved.time.absoluteGameMinutes, 9 * 60 + 1);
    expect(saved.timeLabel, '09:01');
    expect(saved.time.lastRealSyncMillis, greaterThan(0));
  });

  test('controller: yolculuk eylemi 60× ilerler, eylem kayda yazılır ve süre bitince biter', () async {
    final repo = MemoryGameRepository(legacyHome: false);
    final container = makeContainer(repo);
    addTearDown(container.dispose);
    final controller = container.read(gameSessionProvider.notifier);
    await controller.newGame(1, seed: 42);

    final startedTravel = await controller.startTravel(targetId: 'b_kadikoy_02', mode: 'walk');
    expect(startedTravel.ok, isTrue);
    final actionState = container.read(gameSessionProvider).value!.state;
    expect(actionState.time.isAction, isTrue);
    expect(actionState.time.timeMode, GameTimeState.actionMode);
    expect(actionState.time.activeActionId, 'travel:walk:b_kadikoy_02');
    expect(actionState.worldMap.currentBuildingId, isNot('b_kadikoy_02'), reason: 'varışta güncellenir');
    expect(actionState.worldMap.activeRoute, isNotNull, reason: 'aktif rota harita durumunda');
    expect(actionState.worldMap.discoveredPlaceIds, isNot(contains('b_kadikoy_02')));
    final remaining = actionState.time.actionRemainingGameSeconds;
    expect(remaining, greaterThan(0));
    expect(repo.slots[1]!.state.time.isAction, isTrue, reason: 'aktif eylem kayda yazıldı');

    final startMinutes = actionState.time.absoluteGameMinutes;
    controller.tickTime(const Duration(seconds: 1));
    final afterOne = container.read(gameSessionProvider).value!.state;
    expect(afterOne.time.absoluteGameMinutes, startMinutes + 1, reason: '60× = 1 oyun dakikası');
    expect(afterOne.time.actionRemainingGameSeconds, remaining - 60);

    final totalSeconds = remaining ~/ 60;
    for (var i = 0; i < totalSeconds - 1; i++) {
      controller.tickTime(const Duration(seconds: 1));
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    final endState = container.read(gameSessionProvider).value!.state;
    expect(endState.time.isAction, isFalse);
    expect(endState.time.timeMode, GameTimeState.normalMode);
    expect(endState.time.absoluteGameMinutes, startMinutes + totalSeconds);
    expect(endState.worldMap.activeRoute, isNull, reason: 'yolculuk bitince rota temizlenir');
    expect(endState.worldMap.currentBuildingId, 'b_kadikoy_02', reason: 'varışta konum güncellenir');
    expect(endState.worldMap.discoveredPlaceIds, contains('b_kadikoy_02'));
  });

  test('controller: 00:00 gelince günlük simülasyon otomatik çalışır, rapor oluşur', () async {
    final repo = MemoryGameRepository(legacyHome: false);
    final container = makeContainer(repo);
    addTearDown(container.dispose);
    final controller = container.read(gameSessionProvider.notifier);
    await controller.newGame(1, seed: 42);
    final state = container.read(gameSessionProvider).value!.state;
    state.time.absoluteGameMinutes = 23 * 60 + 59;
    container.read(timeSpeedProvider.notifier).state = 60;

    controller.tickTime(const Duration(seconds: 1));
    await Future<void>.delayed(const Duration(milliseconds: 20));

    final after = container.read(gameSessionProvider).value!.state;
    expect(after.day, 1);
    expect(after.time.dayIndex, 1);
    expect(after.timeLabel, '00:00');
    expect(after.dateTimeLabel, '2 Ocak · 00:00');
    expect(after.reports, hasLength(1));
    expect(after.reports.last.day, 1);
    expect(repo.slots[1]!.state.day, 1);
    expect(repo.slots[1]!.state.time.absoluteGameMinutes, 24 * 60);
    expect(container.read(timeSpeedProvider), 1, reason: 'gün dönümünden sonra normal hıza döner');
  });

  test('controller: uyku eylemi gece yarısını otomatik aşar ve 07:00da uyandırır', () async {
    final repo = MemoryGameRepository(legacyHome: false);
    final container = makeContainer(repo);
    addTearDown(container.dispose);
    final controller = container.read(gameSessionProvider.notifier);
    await controller.newGame(1, seed: 42);
    container.read(gameSessionProvider).value!.state.time.absoluteGameMinutes = 23 * 60 + 50;
    final slept = await controller.startSleep();
    expect(slept.ok, isTrue);
    final startedState = container.read(gameSessionProvider).value!.state;
    expect(startedState.time.timeMode, GameTimeState.sleepMode);
    expect(startedState.time.activeActionId, 'sleep');
    container.read(timeSpeedProvider.notifier).state = 60;

    for (var i = 0; i < 15; i++) {
      if (container.read(timeSpeedProvider) != 60) {
        container.read(timeSpeedProvider.notifier).state = 60;
      }
      controller.tickTime(const Duration(seconds: 1));
      await Future<void>.delayed(const Duration(milliseconds: 5));
      if (!container.read(gameSessionProvider).value!.state.time.isAction) break;
    }
    final after = container.read(gameSessionProvider).value!.state;
    expect(after.day, 1);
    expect(after.time.dayIndex, 1);
    expect(after.timeLabel, '07:00');
    expect(after.dateTimeLabel, '2 Ocak · 07:00');
    expect(after.time.isAction, isFalse);
    expect(after.time.timeMode, GameTimeState.normalMode);
    expect(after.reports, isNotEmpty);
  });

  test('controller: gece yarısını aşan komut da günlük simülasyonu otomatik tetikler', () async {
    final repo = MemoryGameRepository(legacyHome: false);
    final container = makeContainer(repo);
    addTearDown(container.dispose);
    final controller = container.read(gameSessionProvider.notifier);
    await controller.newGame(1, seed: 42);
    container.read(gameSessionProvider).value!.state.time.absoluteGameMinutes = 22 * 60 + 30;

    final rested = await controller.restAtHome();
    expect(rested.ok, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final after = container.read(gameSessionProvider).value!.state;
    expect(after.day, 1);
    expect(after.timeLabel, '01:30');
    expect(after.reports, isNotEmpty);
    expect(repo.slots[1]!.state.day, 1);
  });

  test('controller: yemek siparişi 60× bekler; süre bitince bildirim gelir', () async {
    final repo = MemoryGameRepository(legacyHome: false);
    final container = makeContainer(repo);
    addTearDown(container.dispose);
    final controller = container.read(gameSessionProvider.notifier);
    await controller.newGame(1, seed: 42);
    final state = container.read(gameSessionProvider).value!.state;
    state.finance.accounts['asset.cash'] = 10000;
    state.finance.accounts['equity.capital'] = -10000;

    final ordered = await controller.orderFood(poiId: 'poi_5', poiName: 'Kadıköy Kafe', itemId: 'cay');
    expect(ordered.ok, isTrue);
    final startState = container.read(gameSessionProvider).value!.state;
    expect(startState.time.activeActionId, 'food_wait:poi_5');
    expect(startState.time.actionRemainingGameSeconds, 15 * 60);
    final startMinute = startState.time.absoluteGameMinutes;

    for (var i = 0; i < 15; i++) {
      controller.tickTime(const Duration(seconds: 1));
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    final after = container.read(gameSessionProvider).value!.state;
    expect(after.time.isAction, isFalse);
    expect(after.time.absoluteGameMinutes, startMinute + 15, reason: '60× = 15 oyun dakikası');
    expect(after.phone.notifications.any((n) => n.title == 'Siparişin hazır'), isTrue);
  });

  test('controller: eylem sürerken ikinci yolculuk başlatılamaz', () async {
    final container = await started();
    final controller = container.read(gameSessionProvider.notifier);
    expect((await controller.startTravel(targetId: 'b_kadikoy_02', mode: 'walk')).ok, isTrue);
    final second = await controller.startTravel(targetId: 'store', mode: 'walk');
    expect(second.ok, isFalse);
    expect(second.message, contains('sürüyor'));
  });
}
