import 'package:is_simulasyonu/domain/content/content_models.dart';
import 'package:is_simulasyonu/domain/entities/finance.dart';
import 'package:is_simulasyonu/domain/entities/game_state.dart';
import 'package:is_simulasyonu/domain/entities/os_layout.dart';
import 'package:is_simulasyonu/domain/repositories/game_repositories.dart';

import '../test_helpers.dart';

class FakeContentRepository implements ContentRepository {
  @override
  Future<GameContent> load() async => loadTestContent();
}

class MemorySlot {
  MemorySlot(this.name, this.state);
  String name;
  GameState state;
}

/// Hive deposuyla aynı sözleşmeyi bellek içinde uygulayan test deposu.
class MemoryGameRepository implements GameRepository {
  MemoryGameRepository({this.legacyHome = true});

  /// Eski test senaryoları için tüm uygulamalar yüklü ve şirket açık başlar.
  /// AppMarket/NetWork testleri `legacyHome: false` kullanır.
  final bool legacyHome;
  final Map<int, MemorySlot> slots = {};
  int? _lastSlot;

  @override
  Future<List<SaveSlotSummary>> listSlots() async {
    final result = <SaveSlotSummary>[];
    for (final entry in slots.entries) {
      final s = entry.value.state;
      result.add(SaveSlotSummary(
        slotId: entry.key,
        name: entry.value.name,
        companyName: s.company.name,
        day: s.day,
        revision: s.revision,
        cashKurus: s.finance.balance(Accounts.cash),
        updatedAtMillis: 0,
        dateLabel: s.clock.upcomingShortDate(s.day),
      ));
    }
    result.sort((a, b) => a.slotId.compareTo(b.slotId));
    return result;
  }

  @override
  Future<LoadedSave> createSlot({required int slotId, required String name, required GameState initialState}) async {
    if (slots.containsKey(slotId)) throw const SaveException('Kayıt yuvası dolu.');
    final copy = initialState.deepCopy();
    if (legacyHome) {
      copy.phone.layout = OsLayoutState.legacyAll();
      copy.businessStarted = true;
    }
    slots[slotId] = MemorySlot(name, copy);
    _lastSlot = slotId;
    return LoadedSave(slotId: slotId, name: name, state: copy.deepCopy(), recoveredFromBackup: false);
  }

  @override
  Future<LoadedSave> loadSlot(int slotId) async {
    final slot = slots[slotId];
    if (slot == null) throw const SaveException('Bu kayıt yuvasında geçerli bir kayıt yok.');
    _lastSlot = slotId;
    return LoadedSave(slotId: slotId, name: slot.name, state: slot.state.deepCopy(), recoveredFromBackup: false);
  }

  @override
  Future<void> commitSlot({required int slotId, required String name, required GameState state, required List<LedgerTx> journal}) async {
    final slot = slots[slotId];
    if (slot == null) throw const SaveException('Kayıt yuvası bulunamadı.');
    if (slot.state.revision == state.revision) return;
    if (slot.state.revision > state.revision) throw const SaveException('Eski revizyon kaydedilemez.');
    slot.name = name;
    slot.state = state.deepCopy();
  }

  @override
  Future<void> deleteSlot(int slotId) async {
    slots.remove(slotId);
    if (_lastSlot == slotId) _lastSlot = null;
  }

  @override
  Future<int?> lastSlotId() async => _lastSlot;

  @override
  Future<void> setLastSlot(int? slotId) async {
    _lastSlot = slotId;
  }

  @override
  Future<void> close() async {}
}
