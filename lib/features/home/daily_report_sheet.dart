import 'package:flutter/material.dart';

import '../../application/session/game_session.dart';
import '../../core/game_clock.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/entities/finance.dart';
import '../shared/charts.dart';
import '../shared/soft_widgets.dart';

Future<bool?> showDailyReportSheet(BuildContext context, {required GameSession session, required DailyReport report}) {
  return showSoftSheet<bool>(
    context: context,
    builder: (ctx) => _DailyReportContent(session: session, report: report),
    footer: (ctx) => _DailyReportFooter(session: session, report: report),
  );
}

class _DailyReportFooter extends StatelessWidget {
  const _DailyReportFooter({required this.session, required this.report});

  final GameSession session;
  final DailyReport report;

  @override
  Widget build(BuildContext context) {
    final date = session.clock.dateForDayNumber(report.day);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: SoftButton(
                label: 'Tamam',
                variant: SoftButtonVariant.primary,
                onPressed: () => Navigator.of(context).pop(false),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SoftButton(
                label: 'Gelen Kutusu',
                icon: Icons.inbox_rounded,
                variant: SoftButtonVariant.secondary,
                onPressed: () => Navigator.of(context).pop(true),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '${GameClock.monthNames[date.month - 1]} ayı · Gün ${report.day} otomatik kaydedildi',
          style: AppText.small.copyWith(color: AppColors.textMuted),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class _DailyReportContent extends StatelessWidget {
  const _DailyReportContent({required this.session, required this.report});

  final GameSession session;
  final DailyReport report;

  @override
  Widget build(BuildContext context) {
    final date = session.clock.dateForDayNumber(report.day);
    final profitColor = report.netProfitKurus >= 0 ? AppColors.primary : AppColors.danger;
    return SoftSheetBody(
      title: 'Gün ${report.day} tamamlandı',
      subtitle: '${session.clock.dayWithWeekday(date)} ${date.year}  ·  ${formatMoney(report.cashEndKurus, whole: true)} kasa',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KpiTrio(
            items: [
              KpiItem(label: 'Ciro', value: formatMoney(report.revenueKurus, whole: true)),
              KpiItem(label: 'Gider', value: formatMoney(report.totalExpenseKurus, whole: true)),
              KpiItem(label: 'Net kâr', value: formatSignedMoney(report.netProfitKurus), color: profitColor),
            ],
          ),
          const SizedBox(height: 14),
          SoftCard(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            child: Column(
              children: [
                ValueRow(label: 'Satılan ürün', value: '${report.unitsSold} adet'),
                const SoftRowDivider(vertical: 2),
                ValueRow(label: 'Ziyaretçi / alıcı', value: '${report.visitors} / ${report.buyers}'),
                const SoftRowDivider(vertical: 2),
                ValueRow(label: 'Karşılanamayan talep', value: '${report.unitsLost} adet'),
                const SoftRowDivider(vertical: 2),
                ValueRow(label: 'Müşteri memnuniyeti', value: '%${report.avgSatisfaction}'),
                const SoftRowDivider(vertical: 2),
                ValueRow(label: 'İtibar', value: '${report.reputation} / 100'),
              ],
            ),
          ),
          if (report.topProducts.isNotEmpty) ...[
            const SizedBox(height: 14),
            SoftCard(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Günün öne çıkan ürünleri', style: AppText.label),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final p in report.topProducts.take(3))
                        SoftPill('${session.content.productName(p.productId)} · ${p.units} adet'),
                    ],
                  ),
                ],
              ),
            ),
          ],
          if (report.stockoutProducts > 0) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(color: AppColors.warningSoft, borderRadius: BorderRadius.circular(18)),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded, color: AppColors.warning, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${report.stockoutProducts} üründe stok yetmedi. Pazar ekranından sipariş verebilirsin.',
                      style: AppText.small.copyWith(color: AppColors.warning, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
