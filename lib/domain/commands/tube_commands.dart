import '../../core/game_exception.dart';
import '../../core/money.dart';
import '../content/content_models.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../entities/tube.dart';
import '../finance/ledger.dart';
import '../phone/phone_ops.dart';
import 'command_outcome.dart';

/// Tube uygulaması: reklam izleme karşılığı reklam geliri kazandırır.
abstract final class TubeCommands {
  static CommandOutcome watchAd({
    required GameState base,
    required GameContent content,
  }) {
    final day = base.currentDayNumber;
    final state = nextRevisionState(base);
    final tube = state.tube;
    if (tube.lastAdDay != day) {
      tube.lastAdDay = day;
      tube.adsWatchedToday = 0;
    }
    if (tube.adsWatchedToday >= TubeState.maxDailyAds) {
      throw const GameException('Bugün için reklam hakkın doldu. Yarın yeni reklamlar gelecek.');
    }
    tube.adsWatchedToday += 1;
    tube.totalAdsWatched += 1;
    tube.totalRewardKurus += TubeState.adRewardKurus;
    final ledger = LedgerWriter(
      state,
      txDay: day,
      maxRecentTransactions: content.balance.maxRecentTransactions,
    );
    ledger.post('ad_revenue', 'Tube reklam geliri', (tx) {
      tx.debit(Accounts.cash, TubeState.adRewardKurus);
      tx.credit(Accounts.adRevenue, TubeState.adRewardKurus);
    });
    PhoneOps.pushNotification(
      state,
      appId: 'tube',
      title: 'Tube',
      body: 'Reklam izlendi: ${formatMoney(TubeState.adRewardKurus, whole: true)} reklam geliri hesabına eklendi.',
    );
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: List.unmodifiable(ledger.journal),
      message: 'Reklam tamamlandı: ${formatMoney(TubeState.adRewardKurus, whole: true)} kazandın.',
    );
  }
}
