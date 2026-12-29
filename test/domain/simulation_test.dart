import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/core/game_exception.dart';
import 'package:is_simulasyonu/core/game_random.dart';
import 'package:is_simulasyonu/domain/commands/market_commands.dart';
import 'package:is_simulasyonu/domain/commands/staff_commands.dart';
import 'package:is_simulasyonu/domain/content/content_models.dart';
import 'package:is_simulasyonu/domain/engine/market_math.dart';
import 'package:is_simulasyonu/domain/entities/finance.dart';
import 'package:is_simulasyonu/domain/entities/game_state.dart';
import 'package:is_simulasyonu/domain/finance/ledger.dart';

import '../test_helpers.dart';

void main() {
  late GameContent content;
  setUpAll(() => content = loadTestContent());

  group('İçerik ve yeni oyun', () {
    test('katalog, teklifler ve segmentler eksiksiz yüklenir', () {
      expect(content.products.length, 26);
      expect(content.segments.length, 3);
      expect(content.categories.length, 5);
      expect(content.offers.length, greaterThan(50));
      expect(content.bakery.productId, 'p_ekmek');
      expect(content.bakery.name, 'Mahalle Fırını');
      expect(content.bakery.dailyTargetStock, 40);
      for (final p in content.products) {
        if (p.id == content.bakery.productId) {
          expect(content.offersByProduct[p.id] ?? const [], isEmpty, reason: 'Ekmek tedarikçi tekliflerinde yer almaz');
        } else {
          expect(content.offersByProduct[p.id]!.length, greaterThanOrEqualTo(2), reason: p.id);
        }
        expect(p.baseRetailKurus, greaterThan(p.baseWholesaleKurus));
      }
      expect(content.seasonFor(content.product('p_su')).length, 12);
      expect(content.products.every((p) => p.caseSize >= 1), isTrue, reason: 'Her ürünün koli adedi tanımlı');
      expect(content.product('p_ekmek').caseSize, 20);
      expect(content.product('p_su').caseSize, 6);
    });

    test('yeni oyun başlangıç bilançosu ve stoğu doğru kurulur', () {
      final s = newTestGame(content);
      expect(s.day, 0);
      expect(s.revision, 0);
      expect(LedgerMath.cash(s), 0, reason: 'Oyuna sıfır parayla başlanır');
      expect(LedgerMath.capital(s), 0);
      expect(LedgerMath.netAssets(s), 0);
      expect(LedgerMath.totalLiabilities(s), 0);
      expect(s.finance.loans, isEmpty);
      expect(LedgerMath.availableLoanLimit(s, content), greaterThan(0), reason: 'Kuruluş kredisi limiti açık');
      expect(s.products.values.every((p) => p.stockUnits == 0), isTrue);
      expect(s.employees.length, 1);
      expect(s.customers.segments.length, 3);
      expect(s.inbox.length, 3);
      LedgerMath.assertBalanced(s);
      expect(() => LedgerMath.assertBalanced(s), returnsNormally);
    });

    test('sıfır sermayeli oyun kredi çekmeden ilerleyebilir; fırın borcu ve ödenemeyen giderler borç kalır', () {
      final start = newTestGame(content);
      final s = runDays(content, start, 6).state;
      expect(s.day, 6);
      expect(LedgerMath.cash(s), greaterThanOrEqualTo(0), reason: 'Fırından gelen ekmek satılırsa küçük nakit girişi olabilir');
      expect(s.finance.loans, isEmpty);
      expect(LedgerMath.payables(s), greaterThan(0), reason: 'Fırın ekmek bedeli ve diğer giderler borç yazılır');
      expect(s.inbox.any((m) => m.title.contains('Ödeme yapılamadı')), isTrue);
      expect(s.inbox.any((m) => m.title == 'Mahalle Fırını ekmek getirmeye başladı'), isTrue);
      LedgerMath.assertBalanced(s);
    });

    test('hızlı sipariş nakit, yoldaki mal ve kapasiteyi tutarlı değiştirir', () {
      final start = fundedTestGame(content);
      final out = MarketCommands.quickOrder(base: start, content: content);
      final s = out.state;
      expect(out.journal, isNotEmpty);
      expect(s.orders.length, greaterThan(15));
      expect(s.finance.balance(Accounts.cash), lessThan(15000000));
      expect(s.finance.balance(Accounts.goodsInTransit), greaterThan(0));
      expect(s.finance.balance(Accounts.cash) + s.finance.balance(Accounts.goodsInTransit), 15000000);
      expect(s.reservedCapacityUnits, lessThanOrEqualTo(s.store.capacityUnits));
      expect(s.reservedCapacityUnits, greaterThan(300));
      expect(s.orders.every((o) => o.arrivalDay == o.orderedDay + content.offer(o.offerId).leadTimeDays), isTrue);
      expect(s.revision, 1);
      expect(start.revision, 0);
      expect(start.orders, isEmpty);
      LedgerMath.assertBalanced(s);
    });
  });

  group('Günlük simülasyon', () {
    test('hızlı sipariş ertesi gün teslim edilir; satış, rapor ve bildirim oluşur', () {
      final start = stockedTestGame(content);
      final out = runDays(content, start, 5);
      final s = out.state;
      expect(s.day, 5);
      expect(s.revision, start.revision + 5);
      expect(s.reports.length, 5);
      expect(s.reports[0].unitsSold, greaterThan(0), reason: 'Hızlı sipariş 1 gün teslim süreli teklifleri seçer');
      expect(s.reports[2].unitsSold, greaterThan(0));
      expect(s.orders, isEmpty);
      expect(s.products.values.any((p) => p.stockUnits > 0), isTrue);
      final profitFromReports = s.reports.fold<int>(0, (a, r) => a + r.netProfitKurus);
      expect(profitFromReports, LedgerMath.cumulativeProfit(s));
      expect(s.reports.first.revenueKurus, greaterThan(0));
      expect(s.lastReport!.companyValueKurus, greaterThan(0));
      expect(s.inbox.any((m) => m.title == 'Siparişler teslim alındı'), isTrue);
      LedgerMath.assertBalanced(s);
    });

    test('gün ilerletme girdi durumunu değiştirmez ve deterministiktir', () {
      final start = stockedTestGame(content, seed: 7);
      final snapshot = start.toJson();
      final a = runDays(content, start, 25).state;
      expect(start.toJson(), snapshot);

      GameState play(int seed) {
        var s = stockedTestGame(content, seed: seed);
        for (var d = 1; d <= 25; d++) {
          s = runDays(content, s, 1).state;
          if (d % 3 == 0) {
            try {
              s = MarketCommands.quickOrder(base: s, content: content).state;
            } on GameException {
              // Nakit yetersizse sipariş verilmez; iki çalıştırmada da aynı davranış.
            }
          }
        }
        return s;
      }

      final b1 = play(123);
      final b2 = play(123);
      expect(b1.toJson(), b2.toJson());
      expect(GameRandom(deriveSeed(1, 2, 3)).nextUint32(), GameRandom(deriveSeed(1, 2, 3)).nextUint32());
      expect(a.day, 25);
    });

    test('enflasyon maliyet, kira, maaş ve fiyat endekslerini yükseltir', () {
      final start = deepStockGame(content, stockedTestGame(content));
      final offer = content.offersByProduct['p_sut']!.first;
      final initialOffer = MarketMath.offerPrice(start, offer);
      final initialRef = MarketMath.referencePrice(start, content.product('p_sut'));
      final initialRent = MarketMath.monthlyRent(start, content);
      final initialSalary = MarketMath.marketSalary(start, content);
      final after = runDays(content, start, 90).state;
      expect(after.economy.cpiIndexMicros, greaterThan(start.economy.cpiIndexMicros));
      expect(MarketMath.offerPrice(after, offer), greaterThan(initialOffer));
      expect(MarketMath.referencePrice(after, content.product('p_sut')), greaterThan(initialRef));
      expect(MarketMath.monthlyRent(after, content), greaterThan(initialRent));
      expect(MarketMath.marketSalary(after, content), greaterThan(initialSalary));
      expect(after.economy.policyRateBps, inInclusiveRange(500, 7000));
      expect(after.economy.consumerConfidence, inInclusiveRange(15, 92));
    });

    test('yüksek fiyat aynı koşullarda daha az adet satar', () {
      GameState priced(int factorBps) {
        final s = deepStockGame(content, stockedTestGame(content));
        for (final p in content.products) {
          final ref = MarketMath.referencePrice(s, p);
          final day0Ref = (p.baseRetailKurus * s.market.competitorPriceIndexMicros / 1000000).round();
          s.products[p.id]!.priceKurus = (day0Ref * factorBps / 10000).round();
          expect(ref, greaterThan(0));
        }
        return s;
      }

      final cheap = runDays(content, priced(9000), 7).state;
      final expensive = runDays(content, priced(14000), 7).state;
      final cheapUnits = cheap.reports.fold<int>(0, (a, r) => a + r.unitsSold);
      final expensiveUnits = expensive.reports.fold<int>(0, (a, r) => a + r.unitsSold);
      expect(cheapUnits, greaterThan(expensiveUnits));
      expect(cheap.customers.averageSatisfaction, isNot(equals(expensive.customers.averageSatisfaction)));
    });

    test('45 günlük karışık politika boyunca muhasebe ve stok değişmezleri korunur', () {
      var s = stockedTestGame(content, seed: 99);
      for (var d = 1; d <= 45; d++) {
        if (d % 4 == 1) {
          // Fiyatları referansa yakın tut.
          for (final p in content.products) {
            final ref = MarketMath.referencePrice(s, p);
            final next = (ref * (d % 8 == 1 ? 0.97 : 1.03)).round();
            s = MarketCommands.setPrice(base: s, content: content, productId: p.id, priceKurus: next).state;
          }
        }
        if (d % 3 == 2) {
          try {
            s = MarketCommands.quickOrder(base: s, content: content).state;
          } on GameException {
            // Nakit veya kapasite yetersizse atla.
          }
        }
        s = runDays(content, s, 1).state;
        expect(s.day, d);
        expect(s.reports.length, d);
        expect(() => LedgerMath.assertBalanced(s), returnsNormally);
        expect(s.finance.balance(Accounts.cash), greaterThanOrEqualTo(0));
        expect(s.reservedCapacityUnits, lessThanOrEqualTo(s.store.capacityUnits));
        expect(s.products.values.every((p) => p.stockUnits >= 0 && p.totalCostKurus >= 0), isTrue);
        expect(s.reports.fold<int>(0, (a, r) => a + r.netProfitKurus), LedgerMath.cumulativeProfit(s));
        expect(s.inbox.length, lessThanOrEqualTo(content.balance.maxInbox));
      }
      expect(s.reports.where((r) => r.unitsSold > 0).length, greaterThan(20));
    });
  });

  group('Fiyat, sipariş ve personel komutları', () {
    test('fiyat doğrulaması ve güncelleme', () {
      final start = stockedTestGame(content);
      expect(() => MarketCommands.setPrice(base: start, content: content, productId: 'p_ekmek', priceKurus: 1).message,
          throwsA(isA<GameException>()));
      expect(() => MarketCommands.setPrice(base: start, content: content, productId: 'yok', priceKurus: 1000),
          throwsA(isA<GameException>()));
      final out = MarketCommands.setPrice(base: start, content: content, productId: 'p_ekmek', priceKurus: 1500);
      expect(out.state.products['p_ekmek']!.priceKurus, 1500);
      expect(out.journal, isEmpty);
      expect(out.state.revision, start.revision + 1);
    });

    test('sipariş minimum miktar, kapasite ve nakit kontrolleri', () {
      final start = fundedTestGame(content);
      final offer = content.offersByProduct['p_sut']!.first;
      expect(
        () => MarketCommands.placeOrder(base: start, content: content, offerId: offer.id, quantity: offer.minOrderQty - 1),
        throwsA(isA<GameException>()),
      );
      expect(
        () => MarketCommands.placeOrder(base: start, content: content, offerId: offer.id, quantity: 5000),
        throwsA(isA<GameException>()),
      );
      final ok = MarketCommands.placeOrder(base: start, content: content, offerId: offer.id, quantity: offer.minOrderQty);
      expect(ok.state.orders.length, 1);
      expect(ok.state.orders.first.arrivalDay, offer.leadTimeDays);

      // Nakit bitirilip pahalı sipariş denenir.
      final poor = start.deepCopy();
      poor.finance.accounts[Accounts.cash] = 1000;
      expect(
        () => MarketCommands.placeOrder(base: poor, content: content, offerId: offer.id, quantity: offer.minOrderQty),
        throwsA(isA<GameException>()),
      );
    });

    test('personel işe alım, maaş ve çıkış kuralları', () {
      final start = fundedTestGame(content);
      final hired = StaffCommands.hireEmployee(base: start, content: content);
      expect(hired.state.employees.length, 2);
      expect(hired.state.employees.last.salaryKurus, MarketMath.marketSalary(start, content));
      final hired2 = StaffCommands.hireEmployee(base: hired.state, content: content);
      expect(hired2.state.employees.length, 3);
      expect(() => StaffCommands.hireEmployee(base: hired2.state, content: content), throwsA(isA<GameException>()));

      final employee = start.employees.first;
      final raised = StaffCommands.setSalary(
        base: start,
        content: content,
        employeeId: employee.id,
        newSalaryKurus: (employee.salaryKurus * 1.1).round(),
      );
      expect(raised.state.employees.first.salaryKurus, greaterThan(employee.salaryKurus));
      expect(raised.state.employees.first.satisfaction, greaterThan(employee.satisfaction));
      expect(
        () => StaffCommands.setSalary(base: start, content: content, employeeId: employee.id, newSalaryKurus: 1),
        throwsA(isA<GameException>()),
      );

      final fired = StaffCommands.fireEmployee(base: start, content: content, employeeId: employee.id);
      expect(fired.state.employees, isEmpty);
      expect(fired.journal.single.type, 'severance');
      expect(LedgerMath.cash(fired.state), lessThan(LedgerMath.cash(start)));
      LedgerMath.assertBalanced(fired.state);

      // Tazminat gideri bir sonraki günlük rapora yansır ve toplam kârla eşleşir.
      final next = runDays(content, fired.state, 1).state;
      expect(next.reports.single.severanceKurus, greaterThan(0));
      expect(next.reports.fold<int>(0, (a, r) => a + r.netProfitKurus), LedgerMath.cumulativeProfit(next));
    });

    test('kuruluş tarihi ve ay günü hesapları', () {
      final s = newTestGame(content);
      expect(s.clock.dateForDayNumber(1), DateTime.utc(2026, 1, 1));
      expect(s.clock.dateForDayNumber(32), DateTime.utc(2026, 2, 1));
      expect(s.clock.daysInMonth(DateTime.utc(2026, 2, 1)), 28);
      expect(s.clock.weekdayIndex(DateTime.utc(2026, 1, 3)), 5); // Cumartesi
    });
  });
}
