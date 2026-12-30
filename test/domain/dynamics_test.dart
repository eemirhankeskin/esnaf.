import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/domain/engine/market_math.dart';
import 'package:is_simulasyonu/domain/realestate/property_market.dart';

import '../test_helpers.dart';

void main() {
  late final content = loadTestContent();

  test('tedarikçi fiyatları günlük deterministik dalgalanma ile değişir', () {
    final base = fundedTestGame(content);
    final offer = content.offers.first;
    final day0 = MarketMath.offerPrice(base, offer);
    final later = base.deepCopy()..day = 6;
    final day6 = MarketMath.offerPrice(later, offer);
    expect(day6, isNot(day0));
    // Dalgalanma ±%1 içinde kalır (maliyet endeksi sabitken).
    expect((day6 - day0).abs(), lessThanOrEqualTo((day0 * 0.01).ceil() + 1));
  });

  test('Sahibi.com ilan fiyatları gün 0 taban, sonraki günler dinamik', () {
    final state = fundedTestGame(content);
    final prop = content.propertiesById['prop_semt']!;
    expect(PropertyMarket.currentRent(state, prop), prop.monthlyRentKurus);
    expect(PropertyMarket.rentUpdated(state, prop), isFalse);

    final later = state.deepCopy()
      ..day = 12
      ..economy.cpiIndexMicros = (state.economy.cpiIndexMicros * 1.08).round();
    final dynamicRent = PropertyMarket.currentRent(later, prop);
    expect(dynamicRent, isNot(prop.monthlyRentKurus));
    expect(dynamicRent, greaterThan(prop.monthlyRentKurus));
    expect(PropertyMarket.rentUpdated(later, prop), isTrue);

    final sale = content.propertiesById['prop_merkez']!;
    expect(PropertyMarket.currentSalePrice(state, sale), sale.salePriceKurus);
    final dynamicSale = PropertyMarket.currentSalePrice(later, sale);
    expect(dynamicSale, isNot(sale.salePriceKurus));
    expect(dynamicSale, greaterThan(sale.salePriceKurus));
  });

  test('üçüncü günde yakın çevreden cevapsız arama ve Telefon bildirimi gelir', () {
    final out = runDays(content, newTestGame(content), 3);
    final missed = out.state.phone.calls.where((c) => c.missed && !c.outgoing).toList();
    expect(missed, isNotEmpty);
    expect(missed.first.durationSeconds, 0);
    expect(out.state.phone.notifications.any((n) => n.appId == 'phone' && n.body.contains('Cevapsız arama')), isTrue);
  });

  test('kredi taksiti ödenince banka bildirimi oluşur', () {
    final start = takeLoanForTest(content, fundedTestGame(content));
    final out = runDays(content, start, 32);
    final notifications = out.state.phone.notifications.where((n) => n.appId == 'bank_tarim' && n.body.contains('kredi taksiti ödendi'));
    expect(notifications, isNotEmpty);
    expect(notifications.first.body, contains('Kalan anapara'));
  });
}
