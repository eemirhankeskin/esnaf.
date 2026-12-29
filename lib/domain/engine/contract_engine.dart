import '../../core/money.dart';
import '../content/content_models.dart';
import '../entities/game_state.dart';
import 'message_sink.dart';

/// Aktif kira sözleşmelerinin yıllık artış ve süre sonu yenilemelerini işler.
abstract final class ContractEngine {
  static void run({
    required GameState state,
    required GameContent content,
    required int targetDay,
  }) {
    final b = content.balance;
    for (final c in state.contracts.contracts) {
      if (!c.isLease || !c.isActive) continue;

      if (c.endDay > 0 && targetDay >= c.endDay) {
        final months = c.termMonths > 0 ? c.termMonths : 12;
        c.endDay += months * b.monthlyDays;
        pushMessage(
          state,
          maxInbox: b.maxInbox,
          day: targetDay,
          category: 'finans',
          severity: 'info',
          title: 'Kira sözleşmesi yenilendi',
          body: '${c.propertyName} için kira sözleşmesi $months ay daha uzatıldı. '
              'Aylık sözleşme kirası ${formatMoney(c.monthlyRentKurus, whole: true)}.',
          target: 'contracts',
        );
      }

      if (c.annualIncreaseBps > 0 && c.nextIncreaseDay > 0 && targetDay >= c.nextIncreaseDay) {
        c.monthlyRentKurus = c.monthlyRentKurus * (10000 + c.annualIncreaseBps) ~/ 10000;
        c.nextIncreaseDay += 365;
        pushMessage(
          state,
          maxInbox: b.maxInbox,
          day: targetDay,
          category: 'finans',
          severity: 'info',
          title: 'Kira artışı uygulandı',
          body: '${c.propertyName} sözleşmesinde yıllık %${(c.annualIncreaseBps / 100).round()} artış yapıldı. '
              'Yeni aylık sözleşme kirası ${formatMoney(c.monthlyRentKurus, whole: true)}.',
          target: 'contracts',
        );
      }
    }
  }
}
