import '../../core/game_clock.dart';
import '../content/content_models.dart';
import '../entities/game_state.dart';
import 'message_sink.dart';

/// Gün sonu kural tabanlı bildirimler: stok, memnuniyet, personel ve raporlar.
abstract final class EventEngine {
  static void run({
    required GameState state,
    required GameContent content,
    required int targetDay,
    required DateTime date,
  }) {
    final b = content.balance;

    final incomingProductIds = state.orders.map((o) => o.productId).toSet();
    final lowProducts = content.products.where((p) {
      final ps = state.products[p.id]!;
      return ps.stockUnits <= ps.minStock && !incomingProductIds.contains(p.id);
    }).length;

    if (lowProducts > 0) {
      emitOnce(
        state,
        currentDay: targetDay,
        maxInbox: b.maxInbox,
        key: 'low_stock',
        cooldownDays: 2,
        category: 'tedarik',
        severity: 'warning',
        title: 'Stok uyarısı',
        body: '$lowProducts üründe stok minimum seviyenin altında veya tükendi. Pazar ekranından sipariş verebilirsin.',
        target: 'market',
      );
    }

    if (state.customers.averageSatisfaction < 40) {
      emitOnce(
        state,
        currentDay: targetDay,
        maxInbox: b.maxInbox,
        key: 'low_satisfaction',
        cooldownDays: 7,
        category: 'müşteri',
        severity: 'warning',
        title: 'Müşteri memnuniyeti düşük',
        body: 'Memnuniyet %${state.customers.averageSatisfaction}. Fiyatlarını, stok bulunabilirliğini ve hizmet kalitesini gözden geçir.',
        target: 'market',
      );
    }

    if (state.employees.isEmpty) {
      emitOnce(
        state,
        currentDay: targetDay,
        maxInbox: b.maxInbox,
        key: 'no_staff',
        cooldownDays: 3,
        category: 'personel',
        severity: 'warning',
        title: 'Mağazada personel yok',
        body: 'Hizmet kalitesi düşüyor. Personel ekranından yeni çalışan işe alabilirsin.',
        target: 'personnel',
      );
    }

    if (targetDay % 7 == 0) {
      final week = GameClock.weekNumber(targetDay);
      final clock = state.clock;
      final periodStart = clock.shortDateForDayNumber((week - 1) * 7 + 1);
      final periodEnd = clock.shortDateForDayNumber(targetDay);
      emitOnce(
        state,
        currentDay: targetDay,
        maxInbox: b.maxInbox,
        key: 'weekly_report_$week',
        cooldownDays: 100000,
        category: 'rapor',
        severity: 'info',
        title: 'Haftalık rapor hazır',
        body: '$periodStart – $periodEnd döneminin özeti Raporlar ekranında.',
        target: 'reports',
      );
    }

    if (date.day == 1 && targetDay > 1) {
      emitOnce(
        state,
        currentDay: targetDay,
        maxInbox: b.maxInbox,
        key: 'monthly_report_${date.year}_${date.month}',
        cooldownDays: 100000,
        category: 'rapor',
        severity: 'info',
        title: 'Aylık rapor hazır',
        body: 'Geçen ayın gelir tablosu ve performans özeti Raporlar ekranında.',
        target: 'reports',
      );
    }
  }
}
