import '../content/content_models.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';

abstract interface class ContentRepository {
  Future<GameContent> load();
}

class SaveSlotSummary {
  const SaveSlotSummary({
    required this.slotId,
    required this.name,
    required this.companyName,
    required this.day,
    required this.revision,
    required this.cashKurus,
    required this.updatedAtMillis,
  });

  final int slotId;
  final String name;
  final String companyName;
  final int day;
  final int revision;
  final int cashKurus;
  final int updatedAtMillis;

  Map<String, dynamic> toJson() => {
        'slotId': slotId,
        'name': name,
        'companyName': companyName,
        'day': day,
        'revision': revision,
        'cashKurus': cashKurus,
        'updatedAtMillis': updatedAtMillis,
      };

  factory SaveSlotSummary.fromJson(Map<String, dynamic> j) => SaveSlotSummary(
        slotId: (j['slotId'] as num).round(),
        name: j['name'] as String,
        companyName: j['companyName'] as String,
        day: (j['day'] as num).round(),
        revision: (j['revision'] as num).round(),
        cashKurus: (j['cashKurus'] as num).round(),
        updatedAtMillis: (j['updatedAtMillis'] as num).round(),
      );
}

class LoadedSave {
  const LoadedSave({required this.slotId, required this.name, required this.state, required this.recoveredFromBackup});

  final int slotId;
  final String name;
  final GameState state;
  final bool recoveredFromBackup;
}

class SaveException implements Exception {
  const SaveException(this.message);
  final String message;

  @override
  String toString() => message;
}

abstract interface class GameRepository {
  Future<List<SaveSlotSummary>> listSlots();

  Future<LoadedSave> createSlot({required int slotId, required String name, required GameState initialState});

  Future<LoadedSave> loadSlot(int slotId);

  /// Journal önce, yedek ve head sonra yazılır. Aynı revizyon tekrar yazılmaz.
  Future<void> commitSlot({required int slotId, required String name, required GameState state, required List<LedgerTx> journal});

  Future<void> deleteSlot(int slotId);

  Future<int?> lastSlotId();

  Future<void> setLastSlot(int? slotId);

  Future<void> close();
}
