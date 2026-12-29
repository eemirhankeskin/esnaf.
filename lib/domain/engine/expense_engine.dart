import '../../core/money.dart';
import '../content/content_models.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../finance/ledger.dart';
import '../social/npc_events.dart';
import 'market_math.dart';
import 'message_sink.dart';

/// Kira, fatura, maaş, diğer giderler ve fırın borcunun günlük tahakkuku; ödeme günü
/// ödemeleri, gecikme tazminatı ve ödenemeyen maaşların çalışanlara etkisi.
abstract final class ExpenseEngine {
  /// Ödenmemiş yükümlülükler için günlük gecikme tazminatı (baz puan, %0,25).
  static const int overdueDailyPenaltyBps = 25;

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

    final items = <(String, String, String, String)>[
      (Accounts.wagesPayable, 'Maaş ödemesi', 'personel', 'personnel'),
      (Accounts.rentPayable, 'Kira ödemesi', 'finans', 'finance'),
      (Accounts.utilitiesPayable, 'Fatura ödemesi', 'finans', 'finance'),
      (Accounts.otherPayable, 'Diğer gider ödemesi', 'finans', 'finance'),
      (Accounts.bakeryPayable, 'Fırın ödemesi', 'tedarik', 'market'),
    ];

    for (final item in items) {
      final account = item.$1;
      final label = item.$2;
      final category = item.$3;
      final target = item.$4;
      final amount = -state.finance.balance(account);
      if (amount <= 0) continue;

      if (ledger.canAfford(amount)) {
        ledger.post('payment', label, (tx) {
          tx.debit(account, amount);
          tx.credit(Accounts.cash, amount);
        });
      } else {
        if (account == Accounts.wagesPayable) {
          _applyUnpaidWages(state, content);
        }
        emitOnce(
          state,
          currentDay: targetDay,
          maxInbox: b.maxInbox,
          key: 'payment_failed_$account',
          cooldownDays: 3,
          category: category,
          severity: 'warning',
          title: 'Ödeme yapılamadı: $label',
          body: '${formatMoney(amount, whole: true)} ödenemedi; kasada yeterli nakit yok. '
              'Ödeme, nakit yeterli olunca otomatik alınacak; gecikme tazminatı işliyor.',
          target: target,
        );
      }
    }

    _applyOverdueConsequences(state, content, targetDay, ledger, b.maxInbox);
  }

  static void _applyUnpaidWages(GameState state, GameContent content) {
    if (state.employees.isEmpty) return;
    for (final e in state.employees) {
      e.satisfaction = (e.satisfaction - 2).clamp(5, 98);
      e.loyalty = (e.loyalty - 2).clamp(5, 98);
    }
    NpcEvents.wagesUnpaid(
      state: state,
      content: content,
      employeeNames: state.employees.map((e) => e.name).toList(),
    );
  }

  static void _applyOverdueConsequences(
    GameState state,
    GameContent content,
    int targetDay,
    LedgerWriter ledger,
    int maxInbox,
  ) {
    final remaining = LedgerMath.payables(state);
    if (remaining <= 0) {
      state.finance.overduePayableDays = 0;
      return;
    }

    state.finance.overduePayableDays += 1;
    final penalty = remaining * overdueDailyPenaltyBps ~/ 10000;
    if (penalty > 0) {
      ledger.post('payable_late_fee', 'Ödenmeyen yükümlülükler için gecikme tazminatı', (tx) {
        tx.debit(Accounts.fees, penalty);
        tx.credit(Accounts.otherPayable, penalty);
      });
    }
    if (state.finance.overduePayableDays == 1) {
      final b = content.balance;
      state.finance.creditScore = (state.finance.creditScore - 10).clamp(b.creditScoreMin, b.creditScoreMax);
    }
    emitOnce(
      state,
      currentDay: targetDay,
      maxInbox: maxInbox,
      key: 'overdue_payables',
      cooldownDays: 3,
      category: 'finans',
      severity: 'warning',
      title: 'Ödenmemiş yükümlülükler var',
      body: '${formatMoney(remaining + penalty, whole: true)} tutarında ödenmemiş borç var. '
          'Her gün gecikme tazminatı işliyor ve kredi notun düşüyor '
          '(${state.finance.overduePayableDays} gündür gecikme).',
      target: 'finance',
    );
  }
}
