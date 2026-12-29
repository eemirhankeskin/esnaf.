import '../../core/game_exception.dart';
import '../../core/game_random.dart';
import '../../core/money.dart';
import '../content/content_models.dart';
import '../engine/market_math.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../entities/operations.dart';
import '../finance/ledger.dart';
import '../social/npc_events.dart';
import 'command_outcome.dart';

/// İşe alım, çıkarma ve maaş komutları.
abstract final class StaffCommands {
  static CommandOutcome hireEmployee({
    required GameState base,
    required GameContent content,
    int? offeredSalaryKurus,
  }) {
    final b = content.balance;
    if (base.employees.length >= b.maxEmployees) {
      throw GameException('En fazla ${b.maxEmployees} çalışan istihdam edebilirsin.');
    }
    final state = nextRevisionState(base);
    final marketSalary = MarketMath.marketSalary(state, content);
    final salary = offeredSalaryKurus ?? marketSalary;
    if (salary < (marketSalary * 0.8).round()) {
      throw GameException('Teklif edilen maaş piyasa düzeyinin en az %80\'i olmalı (${formatMoney(marketSalary, whole: true)}).');
    }
    if (salary > marketSalary * 3) {
      throw const GameException('Teklif edilen maaş çok yüksek.');
    }

    final usedNames = state.employees.map((e) => e.name).toSet();
    final available = content.names.where((n) => !usedNames.contains(n)).toList();
    final rng = GameRandom(deriveSeed(state.seed, state.revision, RngStreams.hiring));
    final name = available.isNotEmpty ? available[rng.range(0, available.length)] : 'Çalışan ${state.employees.length + 1}';
    final age = rng.range(20, 46);
    final skill = rng.range(42, 78);

    final employee = Employee(
      id: state.allocateId('emp'),
      name: name,
      age: age,
      role: 'Mağaza Çalışanı',
      salaryKurus: salary,
      skill: skill,
      hiredDay: state.day + 1,
      satisfaction: 72,
      loyalty: 62,
    );
    state.employees.add(employee);
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: const [],
      message: '${employee.name} işe alındı. Aylık maaş: ${formatMoney(salary, whole: true)}.',
    );
  }

  static CommandOutcome fireEmployee({
    required GameState base,
    required GameContent content,
    required String employeeId,
  }) {
    final state = nextRevisionState(base);
    final index = state.employees.indexWhere((e) => e.id == employeeId);
    if (index < 0) throw const GameException('Çalışan bulunamadı.');
    final employee = state.employees[index];
    final b = content.balance;
    final severance = (employee.salaryKurus * b.severanceMonths / 10).round() * 10;
    final ledger = LedgerWriter(state, txDay: state.currentDayNumber, maxRecentTransactions: b.maxRecentTransactions);
    if (!ledger.canAfford(severance)) {
      throw GameException('Kıdem tazminatı için yeterli nakit yok. Gereken: ${formatMoney(severance, whole: true)}.');
    }
    if (severance > 0) {
      ledger.post('severance', '${employee.name} kıdem tazminatı', (tx) {
        tx.debit(Accounts.severance, severance);
        tx.credit(Accounts.cash, severance);
      }, relatedId: employee.id);
    }
    state.employees.removeAt(index);
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: List.unmodifiable(ledger.journal),
      message: '${employee.name} işten ayrıldı. Tazminat: ${formatMoney(severance, whole: true)}.',
    );
  }

  static CommandOutcome setSalary({
    required GameState base,
    required GameContent content,
    required String employeeId,
    required int newSalaryKurus,
  }) {
    final state = nextRevisionState(base);
    final employee = state.employees.where((e) => e.id == employeeId).firstOrNull;
    if (employee == null) throw const GameException('Çalışan bulunamadı.');
    final marketSalary = MarketMath.marketSalary(state, content);
    if (newSalaryKurus < (marketSalary * 0.5).round()) {
      throw const GameException('Maaş piyasa düzeyinin yarısının altına düşürülemez.');
    }
    if (newSalaryKurus > marketSalary * 3) {
      throw const GameException('Maaş piyasa düzeyinin üç katını aşamaz.');
    }
    final oldSalary = employee.salaryKurus;
    if (newSalaryKurus == oldSalary) {
      throw const GameException('Maaş zaten bu seviyede.');
    }
    final ratio = (newSalaryKurus - oldSalary) / oldSalary;
    employee.salaryKurus = newSalaryKurus;
    employee.satisfaction = (employee.satisfaction + (ratio * 60).round()).clamp(5, 98);
    employee.loyalty = (employee.loyalty + (ratio * 30).round()).clamp(5, 98);
    employee.lastRaiseDay = state.currentDayNumber;
    NpcEvents.salaryChanged(
      state: state,
      content: content,
      employeeName: employee.name,
      raised: newSalaryKurus > oldSalary,
    );
    return CommandOutcome(
      state: state,
      journal: const [],
      message: '${employee.name} maaşı ${formatMoney(newSalaryKurus, whole: true)} olarak güncellendi.',
    );
  }
}
