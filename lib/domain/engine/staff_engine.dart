import '../content/content_models.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../finance/ledger.dart';
import 'market_math.dart';
import 'message_sink.dart';

/// Günlük maaş tahakkuku ve çalışan memnuniyeti/sadakati.
abstract final class StaffEngine {
  static void run({
    required GameState state,
    required GameContent content,
    required int targetDay,
    required DateTime date,
    required int daysInMonth,
    required int visitors,
    required LedgerWriter ledger,
  }) {
    final b = content.balance;
    final marketSalary = MarketMath.marketSalary(state, content);
    final coverage = MarketMath.staffCoverage(state, content, visitors);

    for (final e in state.employees) {
      if (e.hiredDay > targetDay) continue;

      final dailySalary = (e.salaryKurus / daysInMonth).round();
      if (dailySalary > 0) {
        ledger.post('salary_accrual', '${e.name} maaş tahakkuku', (tx) {
          tx.debit(Accounts.salary, dailySalary);
          tx.credit(Accounts.wagesPayable, dailySalary);
        }, relatedId: e.id);
      }

      final ratio = marketSalary <= 0 ? 1.0 : e.salaryKurus / marketSalary;
      double delta = ((ratio - 1) * 6).clamp(-6.0, 2.5).toDouble();

      if (coverage < 0.90) {
        delta -= ((0.90 - coverage) * 5).clamp(0.0, 3.0);
      } else if (coverage > 1.05) {
        delta += 0.2;
      }

      e.satisfaction = (e.satisfaction + delta).round().clamp(5, 98);
      if (e.satisfaction > e.loyalty + 5) {
        e.loyalty = (e.loyalty + 1).clamp(5, 98);
      } else if (e.satisfaction < e.loyalty - 10) {
        e.loyalty = (e.loyalty - 1).clamp(5, 98);
      }

      if (e.satisfaction < 35) {
        emitOnce(
          state,
          currentDay: targetDay,
          maxInbox: b.maxInbox,
          key: 'employee_low_${e.id}',
          cooldownDays: 10,
          category: 'personel',
          severity: 'warning',
          title: 'Çalışan memnuniyeti düşük',
          body: '${e.name} için memnuniyet %${e.satisfaction}. Maaşını gözden geçirmeyi düşünebilirsin.',
          target: 'personnel',
        );
      }
    }
  }
}
