import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/providers.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/finance/ledger.dart';
import '../shared/goals.dart';
import '../shared/soft_widgets.dart';

class ManagementScreen extends ConsumerWidget {
  const ManagementScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final s = session.state;
    final c = session.content;
    final goals = buildGoals(session);
    final done = goals.where((g) => g.done).length;

    return SubPageScaffold(
      title: 'Yönetim',
      eyebrow: 'Hedefler ve şirket yönü',
      trailing: SoftPill('$done / ${goals.length} hedef'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SoftCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    InitialsAvatar(name: s.company.name, size: 48),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.company.name, style: AppText.cardTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                          const SizedBox(height: 2),
                          const Text('Şahıs işletmesi  ·  Perakende', style: AppText.small),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Şirket değeri', style: AppText.label),
                          const SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(formatMoney(LedgerMath.companyValue(s, c), whole: true), style: AppText.numberCard),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('İtibar', style: AppText.label),
                          const SizedBox(height: 4),
                          Text('${s.company.reputation} / 100', style: AppText.numberCard),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ProgressStat(
                  label: 'Hedef ilerlemesi',
                  progress: goals.isEmpty ? 0 : done / goals.length,
                  valueText: '$done / ${goals.length} tamamlandı',
                ),
              ],
            ),
          ),
          const SectionHeader(title: 'Uzun vadeli hedefler'),
          for (final g in goals) ...[
            _GoalCard(goal: g),
            const SizedBox(height: 10),
          ],
          const SectionHeader(title: 'Sonraki sürüm'),
          SoftCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Şirket grubuna giden yol', style: AppText.bodyStrong),
                const SizedBox(height: 6),
                const Text(
                  'Şirket türleri, yönetim kurulu, pazarlama kampanyaları, rakip satın alma ve çok sektörlü yapı ileride bu ekrana eklenecek. MVP’de odağımız tek mağazayı kârlı ve sürdürülebilir büyütmek.',
                  style: AppText.small,
                ),
                const SizedBox(height: 12),
                const Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    SoftPill.neutral('Limited / A.Ş.'),
                    SoftPill.neutral('Şirket satın alma'),
                    SoftPill.neutral('Yönetim kurulu'),
                    SoftPill.neutral('Pazarlama'),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GoalCard extends StatelessWidget {
  const _GoalCard({required this.goal});

  final GoalItem goal;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: goal.done ? AppColors.successSoft : AppColors.primarySoft, borderRadius: BorderRadius.circular(14)),
                child: Icon(goal.icon, size: 20, color: goal.done ? AppColors.success : AppColors.primary),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(goal.title, style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 2),
                    Text(goal.subtitle, style: AppText.small),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (goal.done)
                const SoftPill.success('Tamamlandı', icon: Icons.check_rounded, fontSize: 11)
              else
                SoftPill('%${(goal.progress * 100).round()}'),
            ],
          ),
          const SizedBox(height: 11),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: goal.progress,
              minHeight: 7,
              backgroundColor: const Color(0xFFE1E8F3),
              valueColor: AlwaysStoppedAnimation<Color>(goal.done ? AppColors.success : AppColors.primary),
            ),
          ),
        ],
      ),
    );
  }
}
