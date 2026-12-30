import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/core/game_exception.dart';
import 'package:is_simulasyonu/domain/commands/tube_commands.dart';
import 'package:is_simulasyonu/domain/content/content_models.dart';
import 'package:is_simulasyonu/domain/entities/finance.dart';
import 'package:is_simulasyonu/domain/entities/tube.dart';
import 'package:is_simulasyonu/domain/finance/ledger.dart';

import '../test_helpers.dart';

void main() {
  late GameContent content;
  setUpAll(() => content = loadTestContent());

  test('Tube reklamı izlemek reklam geliri yazar ve günlük limiti uygular', () {
    var state = newTestGame(content);
    final cashBefore = state.finance.balance(Accounts.cash);
    for (var i = 0; i < TubeState.maxDailyAds; i++) {
      final out = TubeCommands.watchAd(base: state, content: content);
      state = out.state;
      expect(out.message, contains('kazandın'));
      expect(() => LedgerMath.assertBalanced(state), returnsNormally);
    }
    expect(state.finance.balance(Accounts.cash), cashBefore + TubeState.maxDailyAds * TubeState.adRewardKurus);
    expect(state.finance.balance(Accounts.adRevenue), -TubeState.maxDailyAds * TubeState.adRewardKurus);
    expect(state.tube.adsWatchedToday, 3);
    expect(state.tube.totalAdsWatched, 3);
    expect(state.tube.adsRemainingOn(1), 0);
    expect(state.phone.notifications.where((n) => n.appId == 'tube'), hasLength(3));

    expect(
      () => TubeCommands.watchAd(base: state, content: content),
      throwsA(isA<GameException>()),
    );

    // Ertesi gün yeniden reklam hakkı doğar.
    final nextDay = state.deepCopy()..day = 1;
    final out = TubeCommands.watchAd(base: nextDay, content: content);
    expect(out.state.tube.adsWatchedToday, 1);
    expect(out.state.tube.adsRemainingOn(2), 2);
    expect(out.state.tube.totalRewardKurus, 4 * TubeState.adRewardKurus);
  });
}
