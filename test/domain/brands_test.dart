import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/domain/content/content_models.dart';
import 'package:is_simulasyonu/domain/social/chat_text_parser.dart';

import '../test_helpers.dart';

void main() {
  late GameContent content;
  setUpAll(() => content = loadTestContent());

  test('markalar yüklenir; ürün ve araç markaları çözülür', () {
    expect(content.brands, isNotEmpty);
    expect(content.brandName('brand_sut_a'), 'Günay');
    expect(content.product('p_sut').brandId, 'brand_sut_a');
    expect(content.productName('p_sut'), 'Günay Süt 1 L');
    expect(content.productName('p_ekmek'), 'Ekmek 250 g', reason: 'markasız ürün adı değişmez');
    expect(content.car('car_kivilcim').brand, 'Anadolu');
    expect(content.car('car_zirve').brand, 'Beyazıt');
    expect(content.car('car_asil').brandId, 'brand_oto_beyazit');
  });

  test('süt ve cips için alternatif markalar farklı kalite ve fiyatlarla tanımlıdır', () {
    final sut = ['p_sut_eko', 'p_sut', 'p_sut_prem'].map(content.product).toList();
    expect(sut.map((p) => p.brandId).toSet(), hasLength(3));
    expect(sut.map((p) => p.quality).toList(), [52, 68, 84]);
    expect(sut[0].baseRetailKurus < sut[1].baseRetailKurus, isTrue);
    expect(sut[1].baseRetailKurus < sut[2].baseRetailKurus, isTrue);
    expect(sut[0].baseWholesaleKurus < sut[1].baseWholesaleKurus, isTrue);
    expect(sut[1].baseWholesaleKurus < sut[2].baseWholesaleKurus, isTrue);

    final cips = ['p_cips_eko', 'p_cips', 'p_cips_prem'].map(content.product).toList();
    expect(cips.map((p) => p.brandId).toSet(), hasLength(3));
    expect(cips.map((p) => p.quality).toList(), [45, 58, 74]);
    // Her varyantın tedarikçi teklifleri otomatik üretilir.
    for (final p in [...sut, ...cips]) {
      expect(content.offersByProduct[p.id]!.length, greaterThanOrEqualTo(2), reason: p.id);
    }
  });

  test('yeni oyun tüm marka varyantlarını varsayılan fiyat ve minimum stokla başlatır', () {
    final s = newTestGame(content);
    for (final id in ['p_sut_eko', 'p_sut_prem', 'p_cips_eko', 'p_cips_prem']) {
      final ps = s.products[id]!;
      expect(ps.priceKurus, content.product(id).baseRetailKurus);
      expect(ps.minStock, content.product(id).defaultMinStock);
      expect(ps.stockUnits, 0);
    }
  });

  test('sohbet siparişi marka adıyla varyantı seçer; markasız ifade standart varyantı seçer', () {
    final branded = ChatTextParser.parseSupplierOrder('2 koli Altınçıtır cips istiyorum', content);
    expect(branded.productId, 'p_cips_prem');
    expect(branded.quantity, 2);
    expect(branded.byCase, isTrue);
    final generic = ChatTextParser.parseSupplierOrder('2 koli süt istiyorum', content);
    expect(generic.productId, 'p_sut');
  });
}
