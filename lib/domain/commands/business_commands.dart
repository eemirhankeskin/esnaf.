import '../../core/game_exception.dart';
import '../content/content_models.dart';
import '../entities/game_state.dart';
import '../finance/ledger.dart';
import 'command_outcome.dart';

/// Oyuncunun kendi şirketini kurması. Yeni oyun bireysel başlar; şirket
/// kurulunca market/kira/personel gibi işletme motorları devreye girer.
abstract final class BusinessCommands {
  static CommandOutcome startBusiness({
    required GameState base,
    required GameContent content,
    required String companyName,
  }) {
    if (base.businessStarted) throw const GameException('Şirketin zaten kurulu.');
    final name = companyName.trim();
    if (name.length < 2) throw const GameException('Şirket adı en az 2 karakter olmalı.');
    if (name.length > 40) throw const GameException('Şirket adı en fazla 40 karakter olabilir.');
    final state = nextRevisionState(base);
    state.company.name = name;
    state.businessStarted = true;
    if (state.career.headline.isEmpty) {
      state.career.headline = 'Kurucu · $name';
    }
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: const [],
      message: '$name kuruldu. Artık kira, personel ve satış döngüsü işlemeye başlayacak.',
    );
  }
}
