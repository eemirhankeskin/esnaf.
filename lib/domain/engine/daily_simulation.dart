import '../../core/game_clock.dart';
import '../../core/game_exception.dart';
import '../../core/game_random.dart';
import '../content/content_models.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../finance/ledger.dart';
import 'bakery_engine.dart';
import 'card_engine.dart';
import 'career_engine.dart';
import 'contract_engine.dart';
import 'economy_engine.dart';
import 'event_engine.dart';
import 'expense_engine.dart';
import 'finance_engine.dart';
import 'listing_market_engine.dart';
import 'message_sink.dart';
import 'operations_engine.dart';
import 'report_engine.dart';
import 'sales_engine.dart';
import 'social_engine.dart';
import 'staff_engine.dart';
import 'stock_engine.dart';
import 'vehicle_engine.dart';

class SimulationOutcome {
  const SimulationOutcome({required this.state, required this.journal});

  final GameState state;
  final List<LedgerTx> journal;
}

/// Bir oyun gününü sıralı, deterministik ve atomik biçimde işler.
/// Girdi durumu değiştirilmez; hata halinde hiçbir sonuç yayınlanmaz.
abstract final class DailySimulation {
  static SimulationOutcome advance({
    required GameState base,
    required GameContent content,
    required int newRevision,
  }) {
    if (base.finance.bankrupt) {
      throw const GameException('İşletme iflas etti. Bu kayıtta yeni gün ilerletilemez; Ayarlar’dan yeni bir oyun başlatabilirsin.');
    }
    final state = base.deepCopy();
    state.revision = newRevision;

    final targetDay = state.day + 1;
    final clock = state.clock;
    final date = clock.dateForDayNumber(targetDay);
    final daysInMonth = clock.daysInMonth(date);
    final b = content.balance;

    final ledger = LedgerWriter(
      state,
      txDay: targetDay,
      maxRecentTransactions: b.maxRecentTransactions,
    );

    // 1) Makroekonomi ve piyasa endeksleri
    final economyRng = GameRandom(deriveSeed(state.seed, targetDay, RngStreams.economy));
    final shock = EconomyEngine.step(
      state: state,
      content: content,
      targetDay: targetDay,
      date: date,
      rng: economyRng,
    );
    if (shock != null) {
      final template = content.shocksByKind[shock];
      pushMessage(
        state,
        maxInbox: b.maxInbox,
        day: targetDay,
        category: 'ekonomi',
        severity: 'warning',
        title: template?.title ?? 'Ekonomik gelişme',
        body: template?.body ?? 'Piyasa koşulları değişti.',
        target: 'finance',
      );
    }

    final business = state.businessStarted;
    if (business) {
      // 1.5) Kira sözleşmeleri: yıllık artış, yenileme, ihlal ve bakım olayları
      ContractEngine.run(state: state, content: content, targetDay: targetDay, ledger: ledger);

      // 1.6) Sahibi.com ilan pazarı: gelen teklifler ve kira geliri
      ListingMarketEngine.run(state: state, content: content, targetDay: targetDay, ledger: ledger);

      // 1.75) Fırın: her sabah ekmek stoğunu hedefe tamamlar
      BakeryEngine.run(state: state, content: content, targetDay: targetDay, ledger: ledger);

      // 2) Teslimatlar
      OperationsEngine.receiveOrders(
        state: state,
        content: content,
        targetDay: targetDay,
        ledger: ledger,
      );
    }

    // 3) Müşteri, satış, stok, memnuniyet, sadakat, itibar
    var sales = SalesDayResult();
    if (business) {
      final salesRng = GameRandom(deriveSeed(state.seed, targetDay, RngStreams.customers));
      sales = SalesEngine.run(
        state: state,
        content: content,
        targetDay: targetDay,
        date: date,
        rng: salesRng,
        ledger: ledger,
      );

      // 4) Personel tahakkuku ve memnuniyeti
      StaffEngine.run(
        state: state,
        content: content,
        targetDay: targetDay,
        date: date,
        daysInMonth: daysInMonth,
        visitors: sales.visitors,
        ledger: ledger,
      );

      // 5) Gider tahakkukları ve vadesi gelen ödemeler
      ExpenseEngine.run(
        state: state,
        content: content,
        targetDay: targetDay,
        date: date,
        daysInMonth: daysInMonth,
        ledger: ledger,
      );
    }

    // 6) Kredi, gecikme, mevduat
    FinanceEngine.run(
      state: state,
      content: content,
      targetDay: targetDay,
      date: date,
      ledger: ledger,
    );

    // 6.1) Kredi kartı ekstre ve gecikme takibi
    CardEngine.run(state: state, content: content, targetDay: targetDay, date: date, ledger: ledger);

    // 6.15) Araçlar: bakım/aşınma, arıza ve galeri satışı
    VehicleEngine.run(state: state, content: content, targetDay: targetDay, ledger: ledger);

    // 6.25) Borsa: 30 günde bir temettü ödemesi
    StockEngine.run(state: state, content: content, targetDay: targetDay, ledger: ledger);

    // 6.4) NetWork. başvuru değerlendirmesi
    CareerEngine.run(state: state, content: content, targetDay: targetDay);

    // 6.5) Yaşam ve sosyal güncelleme (zaman blokları, ilişki aşınması)
    SocialEngine.run(state: state, content: content, targetDay: targetDay);

    state.day = targetDay;
    // Yeni gün 09:00'da başlar (sürekli saat sıfırlanır).
    state.secondOfDay = GameClock.dayStartSeconds;

    // 7) Olaylar / gelen kutusu
    if (business) {
      EventEngine.run(
        state: state,
        content: content,
        targetDay: targetDay,
        date: date,
      );
    }

    // 8) Günlük rapor
    ReportEngine.build(
      state: state,
      content: content,
      targetDay: targetDay,
      sales: sales,
    );

    // 9) Bütünlük kontrolleri
    LedgerMath.assertBalanced(state);
    if (business && state.reservedCapacityUnits > state.store.capacityUnits) {
      throw StateError('Depo kapasitesi aşıldı.');
    }
    for (final ps in state.products.values) {
      if (ps.stockUnits < 0 || ps.totalCostKurus < 0) {
        throw StateError('Stok miktarı veya maliyeti negatif olamaz: ${ps.productId}');
      }
    }

    return SimulationOutcome(state: state, journal: List.unmodifiable(ledger.journal));
  }
}
