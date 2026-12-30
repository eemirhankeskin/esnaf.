import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../core/game_clock.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/content/content_models.dart';
import '../../domain/entities/finance.dart';
import '../shared/charts.dart';
import '../shared/report_utils.dart';
import '../shared/soft_widgets.dart';

class _PeriodData {
  _PeriodData({required this.label, required this.rangeLabel, required this.summary});
  final String label;
  final String rangeLabel;
  final DailyReport summary;
}

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key, this.embedded = false, this.hideHeader = false});

  final bool embedded;
  final bool hideHeader;

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  int _mode = 0; // 0 haftalık, 1 aylık

  List<_PeriodData> _periods(GameSession session) {
    final reports = session.state.reports;
    final clock = session.clock;
    final result = <_PeriodData>[];
    if (_mode == 0) {
      final groups = <int, List<DailyReport>>{};
      for (final r in reports) {
        groups.putIfAbsent(GameClock.weekNumber(r.day), () => []).add(r);
      }
      for (final entry in groups.entries) {
        final list = entry.value;
        final summary = buildPeriodSummary(reports: reports, fromDay: list.first.day, toDay: list.last.day);
        if (summary != null) {
          result.add(_PeriodData(
            label: '${entry.key}. Hafta',
            rangeLabel: '${clock.shortDateForDayNumber(list.first.day)} – ${clock.shortDateForDayNumber(list.last.day)}',
            summary: summary,
          ));
        }
      }
    } else {
      final groups = <String, List<DailyReport>>{};
      final dates = <String, DateTime>{};
      for (final r in reports) {
        final d = clock.dateForDayNumber(r.day);
        final key = '${d.year}-${d.month.toString().padLeft(2, '0')}';
        groups.putIfAbsent(key, () => []).add(r);
        dates[key] = d;
      }
      for (final entry in groups.entries) {
        final list = entry.value;
        final d = dates[entry.key]!;
        final summary = buildPeriodSummary(reports: reports, fromDay: list.first.day, toDay: list.last.day);
        if (summary != null) {
          result.add(_PeriodData(
            label: '${GameClock.monthNames[d.month - 1]} ${d.year}',
            rangeLabel: '${clock.shortDateForDayNumber(list.first.day)} – ${clock.shortDateForDayNumber(list.last.day)}',
            summary: summary,
          ));
        }
      }
    }
    result.sort((a, b) => b.summary.day.compareTo(a.summary.day));
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final periods = _periods(session);
    final content = session.content;

    return SubPageScaffold(
      embedded: widget.embedded,
      hideHeader: widget.embedded && widget.hideHeader,
      title: 'Raporlar',
      eyebrow: 'Haftalık ve aylık performans',
      trailing: SoftPill('${session.state.reports.length} gün'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedPills(
            labels: const ['Haftalık', 'Aylık'],
            selectedIndex: _mode,
            onChanged: (i) => setState(() => _mode = i),
          ),
          const SizedBox(height: 14),
          if (periods.isEmpty)
            const SoftCard(
              child: SoftEmptyState(
                icon: Icons.insert_chart_outlined_rounded,
                title: 'Henüz rapor yok',
                body: 'İlk günü tamamladığında haftalık ve aylık özetler burada oluşur.',
              ),
            )
          else ...[
            Row(
              children: [
                Expanded(child: Text(periods.first.label, style: AppText.cardTitle.copyWith(fontSize: 22))),
                SoftPill(periods.first.rangeLabel),
              ],
            ),
            const SizedBox(height: 10),
            KpiTrio(
              items: [
                KpiItem(label: 'Ciro', value: formatMoney(periods.first.summary.revenueKurus, whole: true)),
                KpiItem(label: 'Gider', value: formatMoney(periods.first.summary.totalExpenseKurus, whole: true)),
                KpiItem(
                  label: 'Net kâr',
                  value: formatSignedMoney(periods.first.summary.netProfitKurus),
                  color: periods.first.summary.netProfitKurus >= 0 ? AppColors.primary : AppColors.danger,
                ),
              ],
            ),
            const SizedBox(height: 12),
            _PeriodDetail(summary: periods.first.summary, content: content),
            if (periods.length > 1) ...[
              const SectionHeader(title: 'Önceki dönemler'),
              for (final p in periods.skip(1)) ...[
                SoftCard(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(color: AppColors.surfaceMuted, borderRadius: BorderRadius.circular(14)),
                        child: const Icon(Icons.insert_chart_outlined_rounded, size: 20, color: AppColors.primary),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(p.label, style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                            const SizedBox(height: 2),
                            Text('${p.rangeLabel}  ·  Ciro ${formatMoney(p.summary.revenueKurus, whole: true)}', style: AppText.small, maxLines: 1, overflow: TextOverflow.ellipsis),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        formatSignedMoney(p.summary.netProfitKurus),
                        style: AppText.bodyStrong.copyWith(color: p.summary.netProfitKurus >= 0 ? AppColors.primary : AppColors.danger),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
            ],
          ],
        ],
      ),
    );
  }
}

class _PeriodDetail extends StatelessWidget {
  const _PeriodDetail({required this.summary, required this.content});

  final DailyReport summary;
  final GameContent content;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ValueRow(label: 'Satılan ürün', value: '${summary.unitsSold} adet'),
          const SoftRowDivider(vertical: 0),
          ValueRow(label: 'Ziyaretçi / alıcı', value: '${summary.visitors} / ${summary.buyers}'),
          const SoftRowDivider(vertical: 0),
          ValueRow(label: 'Karşılanamayan talep', value: '${summary.unitsLost} adet'),
          const SoftRowDivider(vertical: 0),
          ValueRow(label: 'Ortalama memnuniyet', value: '%${summary.avgSatisfaction}'),
          const SoftRowDivider(vertical: 0),
          ValueRow(label: 'Ortalama itibar', value: '${summary.reputation} / 100'),
          if (summary.topProducts.isNotEmpty) ...[
            const SoftRowDivider(vertical: 0),
            const SizedBox(height: 10),
            const Text('Öne çıkan ürünler', style: AppText.label),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in summary.topProducts) SoftPill('${content.productName(p.productId)} · ${p.units} adet'),
              ],
            ),
            const SizedBox(height: 4),
          ],
        ],
      ),
    );
  }
}
