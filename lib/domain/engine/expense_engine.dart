import '../content/content_models.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../finance/ledger.dart';
import 'market_math.dart';
import 'message_sink.dart';

/// Kira, fatura ve diğer giderlerin günlük tahakkuku ve vadesi gelen ödemeleri.
abstract final class ExpenseEngine {
  static void run({
    required GameState state,
    required GameContent content,
    required int targetDay,
    required DateTime date,
    required int daysInMonth,
    required LedgerWriter ledger,
  }) {
    final b = content.balance;
    final cpi = state.economy.cpiIndexMicros / 1000000.0;

    final rent = MarketMath.dailyRent(state, content, daysInMonth);
    final utilities = (b.baseDailyUtilitiesKurus * cpi).round();
    final other = (b.baseDailyOtherKurus * cpi).round();

    if (rent > 0) {
      ledger.post('rent_accrual', 'Günlük kira tahakkuku', (tx) {
        tx.debit(Accounts.rent, rent);
        tx.credit(Accounts.rentPayable, rent);
      });
    }
    if (utilities > 0) {
      ledger.post('utilities_accrual', 'Günlük elektrik, su ve internet tahakkuku', (tx) {
        tx.debit(Accounts.utilities, utilities);
        tx.credit(Accounts.utilitiesPayable, utilities);
      });
    }
    if (other > 0) {
      ledger.post('other_accrual', 'Günlük diğer işletme gideri', (tx) {
        tx.debit(Accounts.other, other);
        tx.credit(Accounts.otherPayable, other);
      });
    }
    final maintenance = MarketMath.dailyMaintenance(state, daysInMonth);
    if (maintenance > 0) {
      ledger.post('maintenance_accrual', 'Kira sözleşmesi bakım tahakkuku', (tx) {
        tx.debit(Accounts.other, maintenance);
        tx.credit(Accounts.otherPayable, maintenance);
      });
    }

    if (date.day < b.payDay) return;

    const payables = [
      (Accounts.wagesPayable, 'Maaş ödemesi', 'personel'),
      (Accounts.rentPayable, 'Kira ödemesi', 'finans'),
      (Accounts.utilitiesPayable, 'Fatura ödemesi', 'finans'),
      (Accounts.otherPayable, 'Diğer gider ödemesi', 'finans'),
    ];

    for (final item in payables) {
      final account = item.$1;
      final label = item.$2;
      final category = item.$3;
      final amount = -state.finance.balance(account);
      if (amount <= 0) continue;

      if (ledger.canAfford(amount)) {
        ledger.post('payment', label, (tx) {
          tx.debit(account, amount);
          tx.credit(Accounts.cash, amount);
        });
      } else {
        emitOnce(
          state,
          currentDay: targetDay,
          maxInbox: b.maxInbox,
          key: 'payment_failed_$account',
          cooldownDays: 3,
          category: category,
          severity: 'warning',
          title: 'Ödeme yapılamadı: $label',
          body: '${_formatAmount(amount)} ödenemedi; kasada yeterli nakit yok. Ödeme, nakit yeterli olunca otomatik alınacak.',
          target: 'finance',
        );
      }
    }
  }

  static String _formatAmount(int kurus) {
    final lira = (kurus / 100).round();
    final s = lira.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write('.');
      buf.write(s[i]);
    }
    return '₺$buf';
  }
}
