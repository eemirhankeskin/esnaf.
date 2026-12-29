import 'dart:convert';

import 'package:hive_ce_flutter/hive_ce_flutter.dart';

import '../../core/game_clock.dart';
import '../../domain/entities/finance.dart';
import '../../domain/entities/game_state.dart';
import '../../domain/repositories/game_repositories.dart';
import 'save_codec.dart';

/// Hive CE üzerinde 3 yuvalı, otomatik yedekli kayıt deposu.
///
/// Commit sırası: journal → backup → head → index. Her Hive `put` işlemi atomiktir;
/// head yazılmadan önce çöken bir işlemin journal kaydı yetim kalır ve yok sayılır.
class HiveGameRepository implements GameRepository {
  static const int slotCount = 3;
  static const String metaBoxName = 'app_meta';
  static const int stateFormatVersion = SaveCodec.currentFormatVersion;

  Box<dynamic>? _meta;
  Box<dynamic>? _index;
  final Map<int, Box<String>> _slotBoxes = {};

  Future<void> open() async {
    _meta = await Hive.openBox<dynamic>(metaBoxName);
    _index = await Hive.openBox<dynamic>('save_index');
    for (var id = 1; id <= slotCount; id++) {
      _slotBoxes[id] = await Hive.openBox<String>('slot_$id');
    }
  }

  Box<String> _box(int slotId) {
    final box = _slotBoxes[slotId];
    if (box == null) throw SaveException('Geçersiz kayıt yuvası: $slotId');
    return box;
  }

  String _indexKey(int slotId) => 'slot_$slotId';

  SaveSlotSummary _summary(int slotId, String name, GameState state) => SaveSlotSummary(
        slotId: slotId,
        name: name,
        companyName: state.company.name,
        day: state.day,
        revision: state.revision,
        cashKurus: state.finance.balance(Accounts.cash),
        updatedAtMillis: DateTime.now().millisecondsSinceEpoch,
        dateLabel: GameClock(startYear: state.startYear, startMonth: state.startMonth, startDay: state.startDay)
            .upcomingShortDate(state.day),
      );

  Future<void> _writeSummary(int slotId, String name, GameState state) async {
    await _index!.put(_indexKey(slotId), jsonEncode(_summary(slotId, name, state).toJson()));
  }

  String _nameFor(int slotId) {
    final raw = _index!.get(_indexKey(slotId));
    if (raw is String) {
      try {
        final decoded = Map<String, dynamic>.from(jsonDecode(raw) as Map);
        final name = decoded['name'];
        if (name is String && name.isNotEmpty) return name;
      } catch (_) {
        // Özet bozuksa varsayılan ad kullanılır.
      }
    }
    return 'Kayıt $slotId';
  }

  @override
  Future<List<SaveSlotSummary>> listSlots() async {
    final result = <SaveSlotSummary>[];
    for (var id = 1; id <= slotCount; id++) {
      final raw = _index!.get(_indexKey(id));
      if (raw is String) {
        try {
          result.add(SaveSlotSummary.fromJson(Map<String, dynamic>.from(jsonDecode(raw) as Map)));
          continue;
        } catch (_) {
          // Bozuk özet: head/backup üzerinden yeniden kurulur.
        }
      }
      final box = _box(id);
      GameState? state;
      try {
        final head = box.get('head');
        if (head != null) state = SaveCodec.decodeHead(head);
      } catch (_) {
        state = null;
      }
      if (state == null) {
        try {
          final backup = box.get('backup');
          if (backup != null) state = SaveCodec.decodeHead(backup);
        } catch (_) {
          state = null;
        }
      }
      if (state != null) {
        final name = _nameFor(id);
        await _writeSummary(id, name, state);
        result.add(_summary(id, name, state));
      }
    }
    return result;
  }

  @override
  Future<LoadedSave> createSlot({required int slotId, required String name, required GameState initialState}) async {
    final box = _box(slotId);
    final existingHead = box.get('head');
    if (existingHead != null) {
      try {
        SaveCodec.decodeHead(existingHead);
        throw SaveException('Kayıt yuvası $slotId dolu. Önce mevcut kaydı silmelisin.');
      } on SaveException catch (e) {
        if (e.message.contains('dolu')) rethrow;
        // Bozuk kayıt varsa üzerine yazılabilir.
      } catch (_) {
        // Bozuk kayıt varsa üzerine yazılabilir.
      }
    }
    await box.clear();
    await box.put('head', SaveCodec.encodeHead(initialState));
    await _writeSummary(slotId, name, initialState);
    await setLastSlot(slotId);
    return LoadedSave(slotId: slotId, name: name, state: initialState, recoveredFromBackup: false);
  }

  @override
  Future<LoadedSave> loadSlot(int slotId) async {
    final box = _box(slotId);
    final name = _nameFor(slotId);
    final head = box.get('head');

    if (head != null) {
      try {
        final state = SaveCodec.decodeHead(head);
        return LoadedSave(slotId: slotId, name: name, state: state, recoveredFromBackup: false);
      } catch (headError) {
        final backup = box.get('backup');
        if (backup != null) {
          try {
            final state = SaveCodec.decodeHead(backup);
            // Yedek başlığı geçerli: head'i onar ve özeti güncelle.
            await box.put('head', backup);
            await _writeSummary(slotId, name, state);
            await setLastSlot(slotId);
            return LoadedSave(slotId: slotId, name: name, state: state, recoveredFromBackup: true);
          } catch (_) {
            throw SaveException('Kayıt ve yedeği okunamadı: ${headError.toString()}');
          }
        }
        throw SaveException('Kayıt okunamadı: ${headError.toString()}');
      }
    }

    final backup = box.get('backup');
    if (backup != null) {
      try {
        final state = SaveCodec.decodeHead(backup);
        await box.put('head', backup);
        await _writeSummary(slotId, name, state);
        await setLastSlot(slotId);
        return LoadedSave(slotId: slotId, name: name, state: state, recoveredFromBackup: true);
      } catch (_) {
        // aşağıda boş kayıt hatası verilir
      }
    }
    throw const SaveException('Bu kayıt yuvasında geçerli bir kayıt yok.');
  }

  @override
  Future<void> commitSlot({
    required int slotId,
    required String name,
    required GameState state,
    required List<LedgerTx> journal,
  }) async {
    final box = _box(slotId);
    final currentHeadRaw = box.get('head');

    // Idempotent yazma: aynı revizyon zaten kalıcıysa tekrar yazma.
    if (currentHeadRaw != null) {
      final currentRevision = SaveCodec.peekRevision(currentHeadRaw);
      if (currentRevision != null) {
        if (currentRevision == state.revision) return;
        if (currentRevision > state.revision) {
          throw SaveException('Eski revizyon kaydedilemez (mevcut: $currentRevision, yeni: ${state.revision}).');
        }
      }
    }

    // 1) Journal (yetim kalırsa head tarafından referans edilmez, zararsızdır)
    await box.put('journal_${state.revision}', jsonEncode(journal.map((e) => e.toJson()).toList()));

    // 2) Önceki head'i yedekle
    if (currentHeadRaw != null) {
      await box.put('backup', currentHeadRaw);
    }

    // 3) Yeni head'i atomik olarak yaz
    await box.put('head', SaveCodec.encodeHead(state));

    // 4) Yuva özetini güncelle
    await _writeSummary(slotId, name, state);
  }

  @override
  Future<void> deleteSlot(int slotId) async {
    final box = _box(slotId);
    await box.clear();
    await _index!.delete(_indexKey(slotId));
    if (await lastSlotId() == slotId) {
      await setLastSlot(null);
    }
  }

  @override
  Future<int?> lastSlotId() async {
    final raw = _meta!.get('lastSlot');
    return raw is num ? raw.round() : null;
  }

  @override
  Future<void> setLastSlot(int? slotId) async {
    if (slotId == null) {
      await _meta!.delete('lastSlot');
    } else {
      await _meta!.put('lastSlot', slotId);
    }
  }

  @override
  Future<void> close() async {
    await Hive.close();
  }
}
