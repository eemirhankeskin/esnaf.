import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/application/session/providers.dart';
import 'package:is_simulasyonu/application/session/time_flow.dart';
import 'package:is_simulasyonu/core/game_clock.dart';

import '../support/fakes.dart';

void main() {
  test('boşta zaman 1:1 akar: 90 gerçek saniye = 90 oyun saniyesi', () {
    final tick = TimeFlowMath.advance(const TimeFlowState(), const Duration(seconds: 90));
    expect(tick.gameSeconds, 90);
    expect(tick.finished, isFalse);
    expect(tick.flow.isAction, isFalse);
    expect(tick.flow.speed, 1);
  });

  test('eylemde zaman 60× akar: 1 gerçek saniye = 1 oyun dakikası', () {
    const flow = TimeFlowState.action(actionLabel: 'Taksiyle yolda', remainingGameSeconds: 600);
    final tick = TimeFlowMath.advance(flow, const Duration(seconds: 1));
    expect(tick.gameSeconds, 60);
    expect(tick.finished, isFalse);
    expect(tick.flow.remainingGameSeconds, 540);
    expect(tick.flow.remainingMinutes, 9);
    expect(tick.flow.speed, 60);
  });

  test('eylem süresi dolunca akış boştaki 1× hızına döner', () {
    const flow = TimeFlowState.action(actionLabel: 'Yürüyerek yolda', remainingGameSeconds: 30);
    final tick = TimeFlowMath.advance(flow, const Duration(seconds: 1));
    expect(tick.finished, isTrue);
    expect(tick.flow.isAction, isFalse);
    expect(tick.flow.speed, 1);
    expect(tick.gameSeconds, 60);
  });

  test('sıfır veya negatif süre saati ilerletmez', () {
    final tick = TimeFlowMath.advance(const TimeFlowState(), Duration.zero);
    expect(tick.gameSeconds, 0);
    final negative = TimeFlowMath.advance(const TimeFlowState(), const Duration(seconds: -3));
    expect(negative.gameSeconds, 0);
  });

  test('controller: boşta saat 1:1 ilerler ve flushClock saati kaydeder', () async {
    final repo = MemoryGameRepository(legacyHome: false);
    final container = ProviderContainer(overrides: [
      gameRepositoryProvider.overrideWithValue(repo),
      contentRepositoryProvider.overrideWithValue(FakeContentRepository()),
    ]);
    addTearDown(container.dispose);
    final controller = container.read(gameSessionProvider.notifier);
    final created = await controller.newGame(1, seed: 42);
    expect(created.ok, isTrue);
    final start = container.read(gameSessionProvider).value!.state;
    expect(start.secondOfDay, GameClock.dayStartSeconds);

    for (var i = 0; i < 60; i++) {
      controller.tickTime(const Duration(seconds: 1));
    }
    final session = container.read(gameSessionProvider).value!;
    expect(session.state.secondOfDay, GameClock.dayStartSeconds + 60);
    expect(session.state.timeLabel, '09:01');

    await controller.flushClock();
    expect(repo.slots[1]!.state.secondOfDay, GameClock.dayStartSeconds + 60);
    expect(repo.slots[1]!.state.timeLabel, '09:01');
  });

  test('controller: yolculuk eylemi 60× ilerler, süre bitince biter ve saat kaydedilir', () async {
    final repo = MemoryGameRepository(legacyHome: false);
    final container = ProviderContainer(overrides: [
      gameRepositoryProvider.overrideWithValue(repo),
      contentRepositoryProvider.overrideWithValue(FakeContentRepository()),
    ]);
    addTearDown(container.dispose);
    final controller = container.read(gameSessionProvider.notifier);
    await controller.newGame(1, seed: 42);

    final started = await controller.startTravel(targetId: 'b_kadikoy_02', mode: 'walk');
    expect(started.ok, isTrue);
    final flow = container.read(timeFlowProvider);
    expect(flow.isAction, isTrue);
    expect(flow.speed, 60);
    final target = repo.slots[1]!.state.worldMap;
    final moved = container.read(gameSessionProvider).value!.state.worldMap;
    expect(moved.currentBuildingId, 'b_kadikoy_02');
    expect(target.lat, isNot(40.99));
    final startSecond = container.read(gameSessionProvider).value!.state.secondOfDay;

    controller.tickTime(const Duration(seconds: 1));
    expect(container.read(gameSessionProvider).value!.state.secondOfDay, startSecond + 60, reason: '60× hız');
    expect(container.read(timeFlowProvider).remainingGameSeconds, flow.remainingGameSeconds - 60);

    final totalSeconds = flow.remainingGameSeconds ~/ 60;
    for (var i = 0; i < totalSeconds - 1; i++) {
      controller.tickTime(const Duration(seconds: 1));
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    expect(container.read(timeFlowProvider).isAction, isFalse);
    final endState = container.read(gameSessionProvider).value!.state;
    expect(endState.secondOfDay, startSecond + flow.remainingGameSeconds, reason: 'yolculuk süresi kadar ilerledi');
    await Future<void>.delayed(Duration.zero);
    expect(repo.slots[1]!.state.secondOfDay, endState.secondOfDay);
  });

  test('controller: eylem sürerken ikinci yolculuk başlatılamaz', () async {
    final repo = MemoryGameRepository(legacyHome: false);
    final container = ProviderContainer(overrides: [
      gameRepositoryProvider.overrideWithValue(repo),
      contentRepositoryProvider.overrideWithValue(FakeContentRepository()),
    ]);
    addTearDown(container.dispose);
    final controller = container.read(gameSessionProvider.notifier);
    await controller.newGame(1, seed: 42);
    expect((await controller.startTravel(targetId: 'b_kadikoy_02', mode: 'walk')).ok, isTrue);
    final second = await controller.startTravel(targetId: 'store', mode: 'walk');
    expect(second.ok, isFalse);
    expect(second.message, contains('sürüyor'));
  });
}
