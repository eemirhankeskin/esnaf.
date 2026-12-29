import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/core/game_exception.dart';
import 'package:is_simulasyonu/domain/commands/store_commands.dart';
import 'package:is_simulasyonu/domain/content/content_models.dart';
import 'package:is_simulasyonu/domain/entities/game_state.dart';

import '../test_helpers.dart';

void main() {
  late GameContent content;
  setUpAll(() => content = loadTestContent());

  test('dükkân adı değiştirilir, boşluklar temizlenir ve kayda yansır', () {
    final start = newTestGame(content);
    expect(start.store.name, 'Merkez Mağaza');
    final out = StoreCommands.renameStore(
      base: start,
      content: content,
      storeId: start.store.id,
      newName: '  Yıldız   Market  ',
    );
    expect(out.state.store.name, 'Yıldız Market');
    expect(out.state.revision, start.revision + 1);
    expect(out.journal, isEmpty);
    expect(out.message, contains('Yıldız Market'));
    expect(start.store.name, 'Merkez Mağaza', reason: 'Girdi durumu değişmez');

    final reloaded = GameState.fromJson(out.state.toJson());
    expect(reloaded.store.name, 'Yıldız Market');
    expect(reloaded.store.id, start.store.id);
  });

  test('geçersiz dükkân adları reddedilir', () {
    final start = newTestGame(content);
    final invalid = <String>['', 'A', '   ', 'A' * 31, 'Satır\nSonu', 'Sekme\tAdı'];
    for (final name in invalid) {
      expect(
        () => StoreCommands.renameStore(base: start, content: content, storeId: start.store.id, newName: name),
        throwsA(isA<GameException>()),
        reason: 'Reddedilmeli: "$name"',
      );
    }
    expect(
      () => StoreCommands.renameStore(base: start, content: content, storeId: start.store.id, newName: start.store.name),
      throwsA(isA<GameException>()),
    );
    expect(
      () => StoreCommands.renameStore(base: start, content: content, storeId: 'store_yok', newName: 'Yeni Ad'),
      throwsA(isA<GameException>()),
    );
    expect(start.store.name, 'Merkez Mağaza');
  });

  test('otuz karakterlik ad ve Türkçe karakterler kabul edilir', () {
    final start = newTestGame(content);
    const name = 'Şehir Merkezi Özel Mağazası';
    expect(name.length, inInclusiveRange(2, 30));
    final out = StoreCommands.renameStore(base: start, content: content, storeId: start.store.id, newName: name);
    expect(out.state.store.name, name);

    final exactly30 = 'A' * 30;
    final out30 = StoreCommands.renameStore(base: out.state, content: content, storeId: out.state.store.id, newName: exactly30);
    expect(out30.state.store.name.length, 30);
  });
}
