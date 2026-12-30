import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/core/game_clock.dart';
import 'package:is_simulasyonu/domain/commands/social_commands.dart';
import 'package:is_simulasyonu/domain/commands/time_commands.dart';

import '../test_helpers.dart';

void main() {
  final content = loadTestContent();

  test('oyun saati 09:00 başlar ve SS:DD biçiminde gösterilir', () {
    final game = newTestGame(content);
    expect(game.secondOfDay, GameClock.dayStartSeconds);
    expect(game.timeLabel, '09:00');
    expect(GameClock.formatSecondOfDay(0), '00:00');
    expect(GameClock.formatSecondOfDay(12 * 3600 + 7 * 60), '12:07');
    expect(GameClock.formatSecondOfDay(23 * 3600 + 59 * 60), '23:59');
    expect(GameClock.formatSecondOfDay(999999), '23:59');
  });

  test('saat eşikleri kalan zaman bloklarını belirler', () {
    expect(GameClock.slotsForSeconds(9 * 3600), 4);
    expect(GameClock.slotsForSeconds(11 * 3600 + 59 * 60), 4);
    expect(GameClock.slotsForSeconds(12 * 3600), 3);
    expect(GameClock.slotsForSeconds(14 * 3600 + 59 * 60), 3);
    expect(GameClock.slotsForSeconds(15 * 3600), 2);
    expect(GameClock.slotsForSeconds(18 * 3600), 1);
    expect(GameClock.slotsForSeconds(21 * 3600), 0);
    expect(GameClock.slotsForSeconds(23 * 3600), 0);
    expect(GameClock.secondsForSlots(3), 12 * 3600);
    expect(GameClock.secondsForSlots(0), 21 * 3600);
  });

  test('zaman bloğu harcayan eylemler saati bir sonraki blok sınırına taşır', () {
    final base = newTestGame(content);
    final rested = SocialCommands.restAtHome(base: base, content: content).state;
    expect(rested.timeLabel, '12:00');
    expect(rested.social.player.timeSlotsLeft, 3);

    final restedAgain = SocialCommands.restAtHome(base: rested, content: content).state;
    expect(restedAgain.timeLabel, '15:00');
    expect(restedAgain.social.player.timeSlotsLeft, 2);
  });

  test('sürekli saat ilerler, blok eşiğini geçince kalan blokları azaltır ve 23:59da durur', () {
    final game = newTestGame(content);
    game.secondOfDay = 11 * 3600 + 55 * 60;
    TimeCommands.applyElapsed(game, 10 * 60);
    expect(game.timeLabel, '12:05');
    expect(game.social.player.timeSlotsLeft, 3, reason: '12:00 eşiği geçildi');

    TimeCommands.applyElapsed(game, 0);
    TimeCommands.applyElapsed(game, -500);
    expect(game.secondOfDay, 12 * 3600 + 5 * 60);

    TimeCommands.applyElapsed(game, 20 * 3600);
    expect(game.secondOfDay, GameClock.dayEndSeconds);
    expect(game.timeLabel, '23:59');
    expect(game.social.player.timeSlotsLeft, 0);
  });

  test('yeni gün sürekli saati 09:00a, blokları 4e sıfırlar', () {
    final base = newTestGame(content);
    base.secondOfDay = 19 * 3600;
    base.social.player.timeSlotsLeft = 1;
    final out = runDays(content, base, 1);
    expect(out.state.timeLabel, '09:00');
    expect(out.state.secondOfDay, GameClock.dayStartSeconds);
    expect(out.state.social.player.timeSlotsLeft, 4);
  });
}
