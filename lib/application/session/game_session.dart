import '../../core/game_clock.dart';
import '../../domain/content/content_models.dart';
import '../../domain/entities/game_state.dart';

/// Ekranda kullanılan aktif oyun oturumu.
class GameSession {
  const GameSession({
    required this.slotId,
    required this.name,
    required this.content,
    required this.state,
    this.busy = false,
    this.recoveredFromBackup = false,
  });

  final int slotId;
  final String name;
  final GameContent content;
  final GameState state;
  final bool busy;
  final bool recoveredFromBackup;

  GameClock get clock => state.clock;

  GameSession copyWith({GameState? state, bool? busy, bool? recoveredFromBackup}) => GameSession(
        slotId: slotId,
        name: name,
        content: content,
        state: state ?? this.state,
        busy: busy ?? this.busy,
        recoveredFromBackup: recoveredFromBackup ?? this.recoveredFromBackup,
      );
}

class CommandResult {
  const CommandResult(this.ok, this.message);

  final bool ok;
  final String message;

  static const okEmpty = CommandResult(true, '');
}
