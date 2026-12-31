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

  test('uyku ev ister; sabah 06:05-06:40 arası değişken saatte uyanır ve gece yarısını aşabilir', () {
    // Evi olmayan oyuncu uyuyamaz.
    expect(
      () => TimeCommands.sleep(base: newTestGame(content), content: content),
      throwsA(isA<GameException>()),
    );

    final home = content.buildingsById['b_kadikoy_02']!;
    final atHome = giveHome(newTestGame(content));
    atHome.time.absoluteGameMinutes = 23 * 60 + 50;
    atHome.worldMap.lat = home.lat;
    atHome.worldMap.lon = home.lon;
    final wakeMinute = TimeCommands.wakeMinuteFor(atHome);
    expect(wakeMinute, inInclusiveRange(TimeCommands.wakeEarliestMinute, TimeCommands.wakeLatestMinute));
    final slept = TimeCommands.sleep(base: atHome, content: content).state;
    expect(slept.time.timeMode, GameTimeState.sleepMode);
    expect(slept.time.activeActionId, 'sleep');
    final totalMinutes = 24 * 60 + wakeMinute - (23 * 60 + 50);
    expect(slept.time.actionRemainingGameSeconds, totalMinutes * 60);
    expect(slept.social.player.lastSleepMinutes, totalMinutes);
    expect(slept.time.remainingActionLabel, contains('saat'));
    expect(slept.worldMap.lat, home.lat);
    expect(slept.worldMap.lon, home.lon);
    expect(() => TimeCommands.sleep(base: slept, content: content), throwsA(isA<GameException>()));

    // Uyanma saati her gün aynı değildir.
    final wakeVariants = <int>{
      for (var day = 0; day < 6; day++) TimeCommands.wakeMinuteFor(atHome, wakeDayIndex: day),
    };
    expect(wakeVariants.length, greaterThan(1));

    // Evden uzaktaysa eve yürüyüş süresi de eyleme eklenir.
    final outside = giveHome(newTestGame(content));
    outside.time.absoluteGameMinutes = 23 * 60 + 50;
    final sleptOutside = TimeCommands.sleep(base: outside, content: content);
    expect(sleptOutside.message, contains('yürüyüp'));
    expect(sleptOutside.state.worldMap.lat, home.lat);
    expect(sleptOutside.state.worldMap.homeBuildingId, home.id);

    // Sabaha karşı (06:00 öncesi) kısa uyku aynı gün 06:xx'te biter.
    final early = giveHome(newTestGame(content));
    early.time.absoluteGameMinutes = 4 * 60;
    early.worldMap.lat = home.lat;
    early.worldMap.lon = home.lon;
    final shortSleep = TimeCommands.sleep(base: early, content: content).state;
    final earlyWake = TimeCommands.wakeMinuteFor(early);
    expect(shortSleep.social.player.lastSleepMinutes, earlyWake - 4 * 60);

    final woke = TimeCommands.wakeUp(base: slept, content: content).state;
    expect(woke.time.isAction, isFalse);
    expect(woke.time.timeMode, GameTimeState.normalMode);
  });

  test('kalan süre etiketi saat ve dakika olarak yazılır', () {
    expect(formatGameMinutes(214), '3 saat 34 dakika');
    expect(formatGameMinutes(180), '3 saat');
    expect(formatGameMinutes(45), '45 dakika');
    expect(formatGameMinutes(0), '0 dakika');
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
