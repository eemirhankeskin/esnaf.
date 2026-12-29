import '../../core/game_exception.dart';
import '../content/content_models.dart';
import '../entities/game_state.dart';
import 'command_outcome.dart';

/// Gelen kutusu komutları. Muhasebe etkisi yoktur.
abstract final class InboxCommands {
  static CommandOutcome markRead({
    required GameState base,
    required GameContent content,
    required String messageId,
  }) {
    final state = nextRevisionState(base);
    final message = state.inbox.where((m) => m.id == messageId).firstOrNull;
    if (message == null) throw const GameException('Mesaj bulunamadı.');
    message.read = true;
    return CommandOutcome(state: state, journal: const [], message: '');
  }

  static CommandOutcome markAllRead({required GameState base, required GameContent content}) {
    final state = nextRevisionState(base);
    for (final m in state.inbox) {
      m.read = true;
    }
    return CommandOutcome(state: state, journal: const [], message: 'Tüm mesajlar okundu.');
  }
}
