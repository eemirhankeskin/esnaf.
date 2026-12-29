import '../entities/finance.dart';
import '../entities/game_state.dart';

class CommandOutcome {
  const CommandOutcome({required this.state, required this.journal, required this.message});

  final GameState state;
  final List<LedgerTx> journal;
  final String message;
}

/// Başarılı her komut revizyonu bir artırır ve derin kopya üzerinde çalışır.
GameState nextRevisionState(GameState base) {
  final state = base.deepCopy();
  state.revision = base.revision + 1;
  return state;
}
