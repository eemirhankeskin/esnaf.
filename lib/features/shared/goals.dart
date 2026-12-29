import 'package:flutter/material.dart';

import '../../application/session/game_session.dart';
import '../../domain/finance/ledger.dart';

class GoalItem {
  const GoalItem({required this.title, required this.subtitle, required this.progress, required this.done, required this.icon});

  final String title;
  final String subtitle;
  final double progress;
  final bool done;
  final IconData icon;
}

List<GoalItem> buildGoals(GameSession session) {
  final s = session.state;
  final totalRevenue = s.reports.fold<int>(0, (a, r) => a + r.revenueKurus);
  final value = LedgerMath.companyValue(s, session.content);
  final liabilities = LedgerMath.totalLiabilities(s);

  GoalItem goal({
    required String title,
    required String subtitle,
    required int current,
    required int target,
    required IconData icon,
  }) {
    final p = target <= 0 ? 1.0 : (current / target).clamp(0.0, 1.0).toDouble();
    return GoalItem(title: title, subtitle: subtitle, progress: p, done: current >= target, icon: icon);
  }

  final debtProgress = liabilities > 0 ? 0.0 : (s.day / 30).clamp(0.0, 1.0).toDouble();
  return [
    goal(title: 'İlk 100.000 ₺ ciro', subtitle: 'Toplam ciro', current: totalRevenue, target: 10000000, icon: Icons.point_of_sale_rounded),
    goal(title: 'İlk 3 çalışana ulaş', subtitle: 'Aktif ekip', current: s.employees.length, target: 3, icon: Icons.groups_rounded),
    goal(title: '1 milyon ₺ şirket değeri', subtitle: 'Tahmini değer', current: value, target: 100000000, icon: Icons.trending_up_rounded),
    goal(title: '30 günlük istikrar', subtitle: 'Tamamlanan gün', current: s.day, target: 30, icon: Icons.calendar_month_rounded),
    GoalItem(
      title: 'Borçsuz bir işletme',
      subtitle: '30. günde sıfır borç',
      progress: debtProgress,
      done: s.day >= 30 && liabilities == 0,
      icon: Icons.verified_outlined,
    ),
  ];
}

int completedGoalCount(GameSession session) => buildGoals(session).where((g) => g.done).length;
