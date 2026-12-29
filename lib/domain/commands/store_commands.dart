import '../../core/game_exception.dart';
import '../content/content_models.dart';
import '../entities/game_state.dart';
import 'command_outcome.dart';

/// Dükkân adı gibi işletme kimliği komutları. Muhasebe etkisi yoktur.
abstract final class StoreCommands {
  static CommandOutcome renameStore({
    required GameState base,
    required GameContent content,
    required String storeId,
    required String newName,
  }) {
    if (base.store.id != storeId) {
      throw const GameException('Dükkân bulunamadı.');
    }
    if (RegExp(r'[\x00-\x1F\x7F]').hasMatch(newName)) {
      throw const GameException('Dükkân adında geçersiz karakter var.');
    }
    final cleaned = newName.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (cleaned.length < 2) {
      throw const GameException('Dükkân adı en az 2 karakter olmalı.');
    }
    if (cleaned.length > 30) {
      throw const GameException('Dükkân adı en fazla 30 karakter olabilir.');
    }
    if (cleaned == base.store.name) {
      throw const GameException('Dükkân adı zaten bu.');
    }

    final state = nextRevisionState(base);
    state.store.name = cleaned;
    return CommandOutcome(
      state: state,
      journal: const [],
      message: 'Dükkân adı “$cleaned” olarak güncellendi.',
    );
  }
}
