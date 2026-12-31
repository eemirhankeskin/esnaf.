import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/application/session/providers.dart';
import 'package:is_simulasyonu/application/session/time_flow.dart';
import 'package:is_simulasyonu/domain/commands/map_commands.dart';
import 'package:is_simulasyonu/domain/commands/time_commands.dart';
import 'package:is_simulasyonu/domain/map/map_travel.dart';
import 'package:is_simulasyonu/domain/entities/game_time.dart';

import '../support/fakes.dart';
import '../test_helpers.dart';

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

  test('controller: boşta varsayılan x1 hızı (60×) 1 gerçek saniyede 1 oyun dakikası ilerletir', () async {
    final container = await started();
    final controller = container.read(gameSessionProvider.notifier);
    final start = container.read(gameSessionProvider).value!.state.time.absoluteGameMinutes;
    expect(start, 9 * 60);
    expect(container.read(timeSpeedProvider), defaultTimeSpeed);
    expect(timeSpeedOptions, [60, 600]);
    expect(timeSpeedLabel(60), 'x1');
    expect(timeSpeedLabel(600), 'x2');

    controller.tickTime(const Duration(seconds: 1));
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
    controller.tickTime(const Duration(seconds: 1));
    await controller.flushClock();
    final saved = repo.slots[1]!.state;
    expect(saved.time.absoluteGameMinutes, 9 * 60 + 1);
    expect(saved.timeLabel, '09:01');
    expect(saved.time.lastRealSyncMillis, greaterThan(0));
  });

  test('controller: yolculukta bilgi 10 dk ise gerçek 1 dk sürer (10×), eylem kayda yazılır ve bitince biter', () async {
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
    expect(afterOne.time.absoluteGameMinutes, startMinutes, reason: '10× = 1 gerçek saniyede 10 oyun saniyesi');
    expect(afterOne.time.actionRemainingGameSeconds, remaining - 10);

    final totalSeconds = remaining ~/ 60;
    final ticks = (remaining / TimeCommands.travelSpeed).ceil();
    for (var i = 0; i < ticks + 1; i++) {
      controller.tickTime(const Duration(seconds: 1));
      await Future<void>.delayed(const Duration(milliseconds: 2));
      if (!container.read(gameSessionProvider).value!.state.time.isAction) break;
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
    expect(container.read(timeSpeedProvider), defaultTimeSpeed, reason: 'gün dönümünden sonra x1 hızına döner');
  });

  test('controller: uyku eylemi gece yarısını aşar ve değişken sabah saatinde (06:05-06:40) uyandırır', () async {
    final repo = MemoryGameRepository(legacyHome: false);
    final container = makeContainer(repo);
    addTearDown(container.dispose);
    final controller = container.read(gameSessionProvider.notifier);
    await controller.newGame(1, seed: 42);
    final content = loadTestContent();
    final home = content.buildingsById['b_kadikoy_02']!;
    final state = container.read(gameSessionProvider).value!.state;
    giveHome(state);
    state.worldMap.lat = home.lat;
    state.worldMap.lon = home.lon;
    state.time.absoluteGameMinutes = 23 * 60 + 50;
    final wakeMinute = TimeCommands.wakeMinuteFor(state);
    expect(wakeMinute, inInclusiveRange(TimeCommands.wakeEarliestMinute, TimeCommands.wakeLatestMinute));
    final slept = await controller.startSleep();
    expect(slept.ok, isTrue);
    final startedState = container.read(gameSessionProvider).value!.state;
    expect(startedState.time.timeMode, GameTimeState.sleepMode);
    expect(startedState.time.activeActionId, 'sleep');
    container.read(timeSpeedProvider.notifier).state = 60;

    for (var i = 0; i < 25; i++) {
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
    expect(after.time.minuteOfDay, wakeMinute);
    expect(after.time.isAction, isFalse);
    expect(after.time.timeMode, GameTimeState.normalMode);
    expect(after.reports, isNotEmpty);
  });

  test('controller: evi olmayan oyuncu uyuyamaz; ev kiralanınca veya alınınca uyuyabilir', () async {
    final container = await started();
    final controller = container.read(gameSessionProvider.notifier);
    final denied = await controller.startSleep();
    expect(denied.ok, isFalse);
    expect(denied.message, contains('evin olmalı'));
    final content = loadTestContent();
    final home = content.buildingsById['b_kadikoy_02']!;
    final state = container.read(gameSessionProvider).value!.state;
    state.worldMap.homeBuildingId = home.id; // kiralık ev
    state.worldMap.lat = home.lat;
    state.worldMap.lon = home.lon;
    final allowed = await controller.startSleep();
    expect(allowed.ok, isTrue);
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

    controller.tickTime(const Duration(seconds: 1));
    await Future<void>.delayed(const Duration(milliseconds: 2));
    final after = container.read(gameSessionProvider).value!.state;
    expect(after.time.isAction, isFalse);
    expect(after.time.absoluteGameMinutes, startMinute + 15, reason: 'x1 eylem hızıyla 15 oyun dakikası tamamlanır');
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

  test('controller: mesai başlangıcında işte olmayan azar işitir; zamanında varan işitmez', () async {
    final content = loadTestContent();
    final job = content.job('job_market_cashier');
    final walkMinutes = MapTravelMath.quote(
      'walk',
      MapCommands.storeLat,
      MapCommands.storeLon,
      job.workplaceLat,
      job.workplaceLon,
    ).minutes;

    // Geç kalkış: 09:00'a 2 dakika kala yola çıkıp işe geç varır.
    final repo = MemoryGameRepository(legacyHome: false);
    final container = makeContainer(repo);
    addTearDown(container.dispose);
    final controller = container.read(gameSessionProvider.notifier);
    await controller.newGame(1, seed: 42);
    final state = container.read(gameSessionProvider).value!.state;
    state.career.employedJobId = job.id;
    state.time.absoluteGameMinutes = job.workStartMinute - walkMinutes + 2;
    final weekday = state.clock.dateForUpcoming(0).weekday;
    state.career.weeklyLeaveDay = weekday == 7 ? 1 : 7;
    final started = await controller.startTravelToPoint(
      targetId: 'workplace_${job.id}',
      targetName: job.workplaceName,
      lat: job.workplaceLat,
      lon: job.workplaceLon,
      mode: 'walk',
    );
    expect(started.ok, isTrue);
    for (var i = 0; i < (walkMinutes + 2) * 6; i++) {
      controller.tickTime(const Duration(seconds: 1));
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    final late = container.read(gameSessionProvider).value!.state;
    expect(late.worldMap.lat, job.workplaceLat);
    expect(late.worldMap.lon, job.workplaceLon);
    expect(late.career.lateCount, 1);
    expect(late.career.lastLateDay, 0);
    expect(late.inbox.any((m) => m.title == 'Azar işittin'), isTrue);
    expect(late.phone.notifications.any((n) => n.appId == 'isim' && n.title == 'İşe geç kaldın'), isTrue);

    // Zamanında kalkış: işe 1 dakika önce varıp 09:00'da iş yerinde olur.
    final repo2 = MemoryGameRepository(legacyHome: false);
    final container2 = makeContainer(repo2);
    addTearDown(container2.dispose);
    final controller2 = container2.read(gameSessionProvider.notifier);
    await controller2.newGame(1, seed: 42);
    final state2 = container2.read(gameSessionProvider).value!.state;
    state2.career.employedJobId = job.id;
    state2.time.absoluteGameMinutes = job.workStartMinute - walkMinutes - 1;
    final weekday2 = state2.clock.dateForUpcoming(0).weekday;
    state2.career.weeklyLeaveDay = weekday2 == 7 ? 1 : 7;
    expect((await controller2.startTravelToPoint(
      targetId: 'workplace_${job.id}',
      targetName: job.workplaceName,
      lat: job.workplaceLat,
      lon: job.workplaceLon,
      mode: 'walk',
    )).ok, isTrue);
    for (var i = 0; i < walkMinutes * 6; i++) {
      controller2.tickTime(const Duration(seconds: 1));
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    // İşe varıştan sonra normal x1 hızında 1 dakika ilerleyip 09:00 olur.
    controller2.tickTime(const Duration(seconds: 1));
    final onTime = container2.read(gameSessionProvider).value!.state;
    expect(onTime.time.minuteOfDay, job.workStartMinute);
    expect(onTime.career.lateCount, 0);
  });

  test('controller: 60× saat hızında yolculuk 3600× olmaz, 10× (10 oyun saniyesi/sn) akar', () async {
    final repo = MemoryGameRepository(legacyHome: false);
    final container = makeContainer(repo);
    addTearDown(container.dispose);
    final controller = container.read(gameSessionProvider.notifier);
    await controller.newGame(1, seed: 42);
    container.read(timeSpeedProvider.notifier).state = 60;
    expect((await controller.startTravel(targetId: 'b_kadikoy_02', mode: 'walk')).ok, isTrue);
    final startState = container.read(gameSessionProvider).value!.state;
    final remaining = startState.time.actionRemainingGameSeconds;
    final startMinute = startState.time.absoluteGameMinutes;
    expect(remaining, greaterThan(60));
    controller.tickTime(const Duration(seconds: 1));
    final after = container.read(gameSessionProvider).value!.state;
    expect(after.time.isAction, isTrue, reason: 'saat hızı yolculuğu tek tickte bitirmemeli');
    expect(after.time.actionRemainingGameSeconds, remaining - 10);
    expect(after.time.absoluteGameMinutes, startMinute);
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
      controller.tickTime(const Duration(seconds: 1));
    }
    final afterSix = container.read(gameSessionProvider).value!.state;
    expect(afterSix.time.absoluteGameMinutes, startMinute + 1);
  });

  test('controller: completeDay günü gece yarısına taşır, günlük simülasyonu çalıştırır; eylem sürerken reddeder', () async {
    final repo = MemoryGameRepository(legacyHome: false);
    final container = makeContainer(repo);
    addTearDown(container.dispose);
    final controller = container.read(gameSessionProvider.notifier);
    await controller.newGame(1, seed: 42);
    final done = await controller.completeDay();
    expect(done.ok, isTrue);
    final after = container.read(gameSessionProvider).value!.state;
    expect(after.day, 1);
    expect(after.time.dayIndex, 1);
    expect(after.reports, isNotEmpty);
    expect(container.read(timeSpeedProvider), defaultTimeSpeed);

    // Eylem sürerken gün tamamlanamaz.
    await controller.startTravel(targetId: 'b_kadikoy_02', mode: 'walk');
    final denied = await controller.completeDay();
    expect(denied.ok, isFalse);
    expect(denied.message, contains('eylem'));
  });

  test('controller: Vardiyaya Bekle mesai saatine kadar bekler ve vardiyayı otomatik başlatır', () async {
    final repo = MemoryGameRepository(legacyHome: false);
    final container = makeContainer(repo);
    addTearDown(container.dispose);
    final controller = container.read(gameSessionProvider.notifier);
    await controller.newGame(1, seed: 42);
    final content = loadTestContent();
    final job = content.job('job_market_cashier');
    final state = container.read(gameSessionProvider).value!.state;
    state.career.employedJobId = job.id;
    state.career.employedSinceDay = 1;
    state.career.salaryBankId = 'bank_tarim';
    state.banking.demandBalances['bank_tarim'] = 0;
    state.worldMap.lat = job.workplaceLat;
    state.worldMap.lon = job.workplaceLon;
    state.time.absoluteGameMinutes = job.workStartMinute - 30;

    final started = await controller.waitForShift();
    expect(started.ok, isTrue);
    final waiting = container.read(gameSessionProvider).value!.state;
    expect(waiting.time.activeActionId, 'wait_shift');
    expect(waiting.time.actionRemainingGameSeconds, 30 * 60);

    controller.tickTime(const Duration(seconds: 1));
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final after = container.read(gameSessionProvider).value!.state;
    expect(after.time.minuteOfDay, job.workStartMinute);
    expect(after.time.activeActionId, 'work_shift');
    expect(after.time.actionRemainingGameSeconds, job.shiftMinutes * 60);
  });
}
