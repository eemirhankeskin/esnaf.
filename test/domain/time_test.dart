import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/core/game_clock.dart';
import 'package:is_simulasyonu/core/game_exception.dart';
import 'package:is_simulasyonu/domain/commands/social_commands.dart';
import 'package:is_simulasyonu/domain/commands/time_commands.dart';
import 'package:is_simulasyonu/domain/entities/game_time.dart';

import '../test_helpers.dart';

void main() {
  final content = loadTestContent();

  test('oyun zamanı 1. gün 09:00 başlar; tarih + saat biçimi doğru', () {
    final game = newTestGame(content);
    expect(game.time.absoluteGameMinutes, 9 * 60);
    expect(game.time.dayIndex, 0);
    expect(game.timeLabel, '09:00');
    expect(game.dateTimeLabel, '1 Ocak · 09:00');
    expect(GameClock.formatMinuteOfDay(0), '00:00');
    expect(GameClock.formatMinuteOfDay(12 * 60 + 7), '12:07');
    expect(GameClock.formatMinuteOfDay(23 * 60 + 59), '23:59');
  });

  test('zaman bloğu harcayan eylemler saati 3 saat ileri taşır', () {
    final base = newTestGame(content);
    final rested = SocialCommands.restAtHome(base: base, content: content).state;
    expect(rested.timeLabel, '12:00');
    expect(rested.time.absoluteGameMinutes, 12 * 60);
    expect(rested.social.player.timeSlotsLeft, 3);

    final restedAgain = SocialCommands.restAtHome(base: rested, content: content).state;
    expect(restedAgain.timeLabel, '15:00');
    expect(restedAgain.social.player.timeSlotsLeft, 2);
  });

  test('gece yarısı geçilince gün indeksi artar; saat 00:00 olur', () {
    final time = GameTimeState(absoluteGameMinutes: 23 * 60 + 50);
    time.advanceMinutes(20);
    expect(time.dayIndex, 1);
    expect(time.minuteOfDay, 10);
    expect(time.label, '00:10');
  });

  test('eylem başlatma, süre azaltma ve bitirme durumu doğru çalışır', () {
    final time = GameTimeState.initial();
    time.beginAction(id: 'travel:taxi:b_1', label: 'Taksiyle yolda', durationGameSeconds: 600);
    expect(time.isAction, isTrue);
    expect(time.timeMode, GameTimeState.actionMode);
    expect(time.activeActionId, 'travel:taxi:b_1');
    expect(time.remainingActionMinutes, 10);
    time.endAction();
    expect(time.isAction, isFalse);
    expect(time.timeMode, GameTimeState.normalMode);
    expect(time.activeActionId, isNull);
    expect(time.actionRemainingGameSeconds, 0);
  });

  test('zaman durumu kayda yazılıp geri okunur (eylem dahil)', () {
    final game = newTestGame(content);
    game.time.beginAction(id: 'travel:walk:b_1', label: 'Yürüyerek yolda', durationGameSeconds: 420);
    game.time.absoluteGameMinutes = 1500;
    final decoded = jsonDecode(jsonEncode(game.toJson())) as Map<String, dynamic>;
    final restored = GameTimeState.fromJson(Map<String, dynamic>.from(decoded['time'] as Map));
    expect(restored.absoluteGameMinutes, 1500);
    expect(restored.timeMode, GameTimeState.actionMode);
    expect(restored.activeActionId, 'travel:walk:b_1');
    expect(restored.actionLabel, 'Yürüyerek yolda');
    expect(restored.actionRemainingGameSeconds, 420);
  });

  test('saat hızları: normal 1×, eylem/uyku 60×, çarpanla çarpılır', () {
    expect(TimeCommands.speedForMode(GameTimeState.normalMode), 1);
    expect(TimeCommands.speedForMode(GameTimeState.actionMode), 60);
    expect(TimeCommands.speedForMode(GameTimeState.sleepMode), 60);
    expect(TimeCommands.gameSecondsFor(const Duration(seconds: 1), timeMode: GameTimeState.normalMode), 1);
    expect(TimeCommands.gameSecondsFor(const Duration(seconds: 1), timeMode: GameTimeState.actionMode), 60);
    expect(
      TimeCommands.gameSecondsFor(const Duration(seconds: 1), timeMode: GameTimeState.actionMode, speedMultiplier: 60),
      3600,
    );
    expect(TimeCommands.gameSecondsFor(Duration.zero, timeMode: GameTimeState.normalMode), 0);
    expect(TimeCommands.gameSecondsFor(const Duration(seconds: -2), timeMode: GameTimeState.actionMode), 0);
  });

  test('uyku eylemi sabah 07:00a kadar sürer ve gece yarısını aşabilir', () {
    final morning = TimeCommands.sleep(base: newTestGame(content)).state;
    expect(morning.time.timeMode, GameTimeState.sleepMode);
    expect(morning.time.activeActionId, 'sleep');
    expect(morning.time.actionRemainingGameSeconds, (22 * 3600));
    expect(() => TimeCommands.sleep(base: morning), throwsA(isA<GameException>()));

    final late = newTestGame(content);
    late.time.absoluteGameMinutes = 23 * 60 + 50;
    final slept = TimeCommands.sleep(base: late).state;
    expect(slept.time.actionRemainingGameSeconds, (7 * 60 + 10) * 60);
    expect(slept.social.player.lastSleepMinutes, 7 * 60 + 10);
    final early = newTestGame(content);
    early.time.absoluteGameMinutes = 4 * 60;
    final shortSleep = TimeCommands.sleep(base: early).state;
    expect(shortSleep.social.player.lastSleepMinutes, 3 * 60);
    final woke = TimeCommands.wakeUp(base: slept, content: content).state;
    expect(woke.time.isAction, isFalse);
    expect(woke.time.timeMode, GameTimeState.normalMode);
  });

  test('günlük simülasyon zamanı sıfırlamaz; gece 00:00 korunur', () {
    final base = newTestGame(content);
    base.time.absoluteGameMinutes = 1440;
    final out = runDays(content, base, 1);
    expect(out.state.day, 1);
    expect(out.state.time.absoluteGameMinutes, 1440);
    expect(out.state.timeLabel, '00:00');
    expect(out.state.dateTimeLabel, '2 Ocak · 00:00');
    expect(out.state.social.player.timeSlotsLeft, 4);
  });
}
