import 'package:flutter/material.dart';

import '../../application/session/game_session.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/engine/market_math.dart';
import '../../domain/entities/finance.dart';
import '../../domain/finance/ledger.dart';
import '../shared/charts.dart';
import '../shared/report_utils.dart';
import '../shared/soft_widgets.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key, required this.session, required this.onOpenInbox, required this.onOpenTarget});

  final GameSession session;
  final VoidCallback onOpenInbox;
  final ValueChanged<String> onOpenTarget;

  @override
  Widget build(BuildContext context) {
    final s = session.state;
    final content = session.content;
    final clock = session.clock;
    final upcoming = clock.dateForUpcoming(s.day);
    final last = s.lastReport;
    final previous = s.reports.length >= 2 ? s.reports[s.reports.length - 2] : null;
    final companyValue = LedgerMath.companyValue(s, content);

    String valuePill = 'Yeni işletme';
    if (last != null && previous != null && previous.companyValueKurus > 0) {
      final ratio = (last.companyValueKurus - previous.companyValueKurus) / previous.companyValueKurus;
      valuePill = '${ratio >= 0 ? '+' : ''}${formatPercent(ratio * 100, digits: 1)} dün';
    } else if (last != null) {
      valuePill = 'İlk gün';
    }

    final pointValues = last7DayPoints(session);
    final capacity = s.store.capacityUnits;
    final reserved = s.reservedCapacityUnits;
    final cash = LedgerMath.cash(s);
    final fixedMonthly = MarketMath.monthlyRent(s, content) +
        (MarketMath.marketSalary(s, content) * s.employees.length) +
        (content.balance.baseDailyUtilitiesKurus * 30 * s.economy.cpiIndexMicros / 1000000) +
        (content.balance.baseDailyOtherKurus * 30 * s.economy.cpiIndexMicros / 1000000);
    final bufferProgress = fixedMonthly <= 0 ? 0.0 : (cash / (fixedMonthly * 3)).clamp(0.0, 1.0).toDouble();

    return ListView(
      padding: const EdgeInsets.only(bottom: 170),
      children: [
        PageHeader(
          eyebrow: '${s.company.name}  ·  ${clock.dayWithWeekday(upcoming)}',
          title: 'Merhaba, Patron',
          useDisplayStyle: true,
          trailing: InitialsAvatar(name: s.company.name, size: 46),
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 12),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Şirket nabzı
              SoftCard(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(child: Text('Şirket nabzı', style: AppText.cardTitle)),
                        SoftPill(clock.upcomingShortDate(s.day)),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: ProgressStat(
                            label: 'Memnuniyet',
                            progress: s.customers.averageSatisfaction / 100,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: ProgressStat(
                            label: 'İtibar',
                            progress: s.company.reputation / 100,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: ProgressStat(
                            label: 'Stok doluluğu',
                            progress: capacity <= 0 ? 0 : reserved / capacity,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Şirket değeri + grafik
              SoftCard(
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Şirket değeri', style: AppText.label),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(formatMoney(companyValue, whole: true), style: AppText.numberHero),
                    ),
                    const SizedBox(height: 10),
                    SoftPill(valuePill, icon: Icons.trending_up_rounded),
                    const SizedBox(height: 16),
                    PairedBarChart(points: pointValues, height: 148),
                    const SizedBox(height: 10),
                    const ChartLegend(incomeLabel: 'Ciro', expenseLabel: 'Gider'),
                    const SizedBox(height: 4),
                    const Text('Tahmini değer: net varlıklar + son 30 gün kâr beklentisi', style: AppText.small),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Günlük özet
              Row(
                children: [
                  const Expanded(child: Text('Günlük özet', style: AppText.cardTitle)),
                  SoftPill.neutral(last != null ? clock.shortDateForDayNumber(last.day) : 'Henüz satış yok'),
                ],
              ),
              const SizedBox(height: 10),
              KpiTrio(
                items: [
                  KpiItem(label: 'Ciro', value: formatMoney(last?.revenueKurus ?? 0, whole: true)),
                  KpiItem(label: 'Gider', value: formatMoney(last?.totalExpenseKurus ?? 0, whole: true)),
                  KpiItem(
                    label: 'Net kâr',
                    value: formatSignedMoney(last?.netProfitKurus ?? 0),
                    color: (last?.netProfitKurus ?? 0) >= 0 ? AppColors.primary : AppColors.danger,
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Öncelikli işler
              _PriorityCard(session: session, onOpenTarget: onOpenTarget),
              const SizedBox(height: 14),

              // Gelen kutusu önizleme
              Row(
                children: [
                  const Expanded(child: Text('Gelen kutusu', style: AppText.cardTitle)),
                  SoftButton(label: 'Tümü', dense: true, variant: SoftButtonVariant.secondary, onPressed: onOpenInbox),
                ],
              ),
              const SizedBox(height: 10),
              SoftCard(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
                child: s.inbox.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text('Yeni mesaj yok. İşler yolunda görünüyor.', style: AppText.meta),
                      )
                    : Column(
                        children: [
                          for (var i = 0; i < s.inbox.length.clamp(0, 2); i++) ...[
                            if (i > 0) const SoftRowDivider(vertical: 2),
                            _InboxPreviewRow(
                              message: s.inbox[i],
                              dateLabel: clock.shortDateForDayNumber(s.inbox[i].day),
                              onTap: onOpenInbox,
                            ),
                          ],
                        ],
                      ),
              ),
              const SizedBox(height: 14),

              // Alt iki kart
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: SoftCard(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Kasa', style: AppText.label),
                          const SizedBox(height: 6),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(formatMoney(cash, whole: true), style: AppText.numberCard),
                          ),
                          const SizedBox(height: 14),
                          ProgressStat(
                            label: '3 aylık gider tamponu',
                            progress: bufferProgress,
                            valueText: '%${(bufferProgress * 100).round()}',
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SoftCard(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Depo', style: AppText.label),
                          const SizedBox(height: 6),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text('$reserved / $capacity', style: AppText.numberCard),
                          ),
                          const SizedBox(height: 14),
                          ProgressStat(
                            label: 'Rezerve kapasite',
                            progress: capacity <= 0 ? 0 : reserved / capacity,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ],
    );
  }
}

class _PriorityCard extends StatelessWidget {
  const _PriorityCard({required this.session, required this.onOpenTarget});

  final GameSession session;
  final ValueChanged<String> onOpenTarget;

  @override
  Widget build(BuildContext context) {
    final s = session.state;
    final items = <_PriorityData>[];
    for (final m in s.inbox.where((m) => !m.read && m.severity == 'warning')) {
      items.add(_PriorityData(title: m.title, pill: 'Acil', target: m.target, icon: Icons.error_outline_rounded, warning: true));
      if (items.length == 3) break;
    }
    if (items.length < 3 && LedgerMath.cash(s) == 0 && s.finance.loans.isEmpty) {
      items.add(const _PriorityData(title: 'Kuruluş kredisi çek ve işini kur', pill: 'Finans', target: 'finance', icon: Icons.account_balance_wallet_outlined, warning: false));
    }
    if (items.length < 3 && s.totalStockUnits == 0 && s.orders.isEmpty) {
      items.add(const _PriorityData(title: 'İlk siparişini ver', pill: 'Bugün', target: 'market', icon: Icons.local_shipping_outlined, warning: false));
    }
    if (items.length < 3 && s.orders.isNotEmpty) {
      items.add(_PriorityData(title: 'Bekleyen ${s.orders.length} siparişi takip et', pill: '${s.orders.length}', target: 'market', icon: Icons.local_shipping_outlined, warning: false));
    }
    if (items.length < 3 && (s.finance.loans.isNotEmpty || LedgerMath.payables(s) > 0)) {
      items.add(_PriorityData(title: 'Ödemeleri ve krediyi kontrol et', pill: 'Finans', target: 'finance', icon: Icons.account_balance_outlined, warning: false));
    }
    if (items.length < 3 && s.employees.isEmpty) {
      items.add(const _PriorityData(title: 'Mağazaya personel al', pill: 'Ekip', target: 'personnel', icon: Icons.person_add_alt_1_outlined, warning: false));
    }
    if (items.length < 3 && items.isEmpty) {
      items.add(const _PriorityData(title: 'Fiyatları ve stoğu gözden geçir', pill: 'Bugün', target: 'market', icon: Icons.tune_rounded, warning: false));
    }

    return SoftCard(
      padding: const EdgeInsets.fromLTRB(18, 16, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(
              children: [
                const Expanded(child: Text('Öncelikli işler', style: AppText.cardTitle)),
                SoftPill.neutral('${items.length} öneri'),
              ],
            ),
          ),
          const SizedBox(height: 8),
          for (final item in items)
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: item.target == 'none' ? null : () => onOpenTarget(item.target),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(color: item.warning ? AppColors.warningSoft : AppColors.surfaceMuted, shape: BoxShape.circle),
                      child: Icon(item.icon, size: 18, color: item.warning ? AppColors.warning : AppColors.primary),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(item.title, style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                    const SizedBox(width: 8),
                    SoftPill(item.pill, background: item.warning ? AppColors.warningSoft : AppColors.primarySoft, foreground: item.warning ? AppColors.warning : AppColors.primary, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6)),
                    const SizedBox(width: 2),
                    const Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.textMuted),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PriorityData {
  const _PriorityData({required this.title, required this.pill, required this.target, required this.icon, required this.warning});
  final String title;
  final String pill;
  final String target;
  final IconData icon;
  final bool warning;
}

class _InboxPreviewRow extends StatelessWidget {
  const _InboxPreviewRow({required this.message, required this.dateLabel, required this.onTap});

  final InboxMessage message;
  final String dateLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final warning = message.severity == 'warning' || message.severity == 'danger';
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
        child: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: message.read ? AppColors.divider : (warning ? AppColors.warning : AppColors.primary), shape: BoxShape.circle),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(message.title, style: AppText.bodyStrong.copyWith(fontWeight: message.read ? FontWeight.w600 : FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Text(message.body, style: AppText.small, maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(dateLabel, style: AppText.small.copyWith(color: AppColors.textMuted)),
          ],
        ),
      ),
    );
  }
}
