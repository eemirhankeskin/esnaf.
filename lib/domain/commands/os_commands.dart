import '../../core/game_exception.dart';
import '../content/content_models.dart';
import '../entities/game_state.dart';
import '../entities/os_layout.dart';
import '../finance/ledger.dart';
import 'command_outcome.dart';

/// AppMarket ve ana ekran yerleşimi komutları.
abstract final class OsCommands {
  static CommandOutcome installApp({
    required GameState base,
    required GameContent content,
    required String appId,
  }) {
    if (!OsLayoutState.allApps.contains(appId)) throw const GameException('Uygulama bulunamadı.');
    if (base.phone.layout.isInstalled(appId)) throw const GameException('Bu uygulama zaten yüklü.');
    final state = nextRevisionState(base);
    state.phone.layout.installApp(appId);
    LedgerMath.assertBalanced(state);
    return CommandOutcome(state: state, journal: const [], message: 'Uygulama indirildi.');
  }

  static CommandOutcome uninstallApp({
    required GameState base,
    required GameContent content,
    required String appId,
  }) {
    if (base.phone.layout.isSystemApp(appId)) {
      throw const GameException('Sistem uygulamaları kaldırılamaz.');
    }
    if (!base.phone.layout.isInstalled(appId)) throw const GameException('Uygulama yüklü değil.');
    final state = nextRevisionState(base);
    state.phone.layout.uninstallApp(appId);
    LedgerMath.assertBalanced(state);
    return CommandOutcome(state: state, journal: const [], message: 'Uygulama kaldırıldı; verileri korunuyor.');
  }

  static CommandOutcome installWidget({
    required GameState base,
    required GameContent content,
    required String widgetId,
  }) {
    if (widgetId != 'weather') throw const GameException('Widget bulunamadı.');
    if (base.phone.layout.hasWidget(widgetId)) throw const GameException('Bu widget zaten ana ekranda.');
    final state = nextRevisionState(base);
    state.phone.layout.installWidget(widgetId);
    LedgerMath.assertBalanced(state);
    return CommandOutcome(state: state, journal: const [], message: 'Widget ana ekrana eklendi.');
  }

  static CommandOutcome removeWidget({
    required GameState base,
    required GameContent content,
    required String widgetId,
  }) {
    if (widgetId == 'day') throw const GameException('Gün widget’ı oyun motorudur; kaldırılamaz.');
    if (!base.phone.layout.hasWidget(widgetId)) throw const GameException('Widget ana ekranda değil.');
    final state = nextRevisionState(base);
    state.phone.layout.uninstallWidget(widgetId);
    LedgerMath.assertBalanced(state);
    return CommandOutcome(state: state, journal: const [], message: 'Widget ana ekrandan kaldırıldı.');
  }

  static CommandOutcome moveHomeItem({
    required GameState base,
    required GameContent content,
    required String key,
    required int page,
    required int col,
    required int row,
  }) {
    final layout = base.phone.layout;
    final item = layout.itemFor(key);
    if (item == null) throw const GameException('Ana ekranda böyle bir öğe yok.');
    final state = nextRevisionState(base);
    final moved = state.phone.layout.moveItem(key, page, col, row);
    if (!moved) throw const GameException('Buraya taşınamaz.');
    LedgerMath.assertBalanced(state);
    return CommandOutcome(state: state, journal: const [], message: '');
  }
}
