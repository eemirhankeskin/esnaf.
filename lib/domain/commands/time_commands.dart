import '../../core/game_clock.dart';
import '../entities/game_state.dart';

/// Sürekli oyun saati yardımcıları. Deterministik ve yalnızca verilen
/// geçen süreye (oyun saniyesi) göre ilerler; duvar saati kullanmaz.
abstract final class TimeCommands {
  /// Oyun saatini [gameSeconds] kadar ilerletir (en fazla 23:59:59).
  /// Saat ilgili eşiği geçtiyse kalan zaman bloklarını da azaltır.
  static void applyElapsed(GameState state, int gameSeconds) {
    if (gameSeconds <= 0) return;
    final next = (state.secondOfDay + gameSeconds).clamp(0, GameClock.dayEndSeconds);
    if (next == state.secondOfDay) return;
    state.secondOfDay = next;
    final maxSlots = GameClock.slotsForSeconds(next);
    if (state.social.player.timeSlotsLeft > maxSlots) {
      state.social.player.timeSlotsLeft = maxSlots;
    }
  }
}
