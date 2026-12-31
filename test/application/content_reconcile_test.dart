import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/application/session/providers.dart';

import '../support/fakes.dart';

void main() {
  test('eski kayıtta eksik marka varyantları yüklenirken tamamlanır', () async {
    final repo = MemoryGameRepository(legacyHome: false);
    final container = ProviderContainer(overrides: [
      gameRepositoryProvider.overrideWithValue(repo),
      contentRepositoryProvider.overrideWithValue(FakeContentRepository()),
    ]);
    addTearDown(container.dispose);
    final controller = container.read(gameSessionProvider.notifier);
    expect((await controller.newGame(1, seed: 42)).ok, isTrue);

    final saved = repo.slots[1]!.state;
    saved.products.remove('p_sut_prem');
    saved.products.remove('p_cips_eko');

    expect((await controller.loadSlot(1)).ok, isTrue);
    final content = await container.read(gameContentProvider.future);
    final state = container.read(gameSessionProvider).value!.state;
    for (final id in ['p_sut_prem', 'p_cips_eko']) {
      expect(state.products.containsKey(id), isTrue, reason: id);
      expect(state.products[id]!.priceKurus, content.product(id).baseRetailKurus);
      expect(state.products[id]!.minStock, content.product(id).defaultMinStock);
    }
  });
}
