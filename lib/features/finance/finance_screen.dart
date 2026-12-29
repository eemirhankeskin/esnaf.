import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../core/game_clock.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/entities/finance.dart';
import '../../domain/finance/ledger.dart';
import '../shared/charts.dart';
import '../shared/report_utils.dart';
import '../shared/soft_widgets.dart';
import 'bank_sheets.dart';

class FinanceScreen extends ConsumerStatefulWidget {
  const FinanceScreen({super.key, required this.session});

  final GameSession session;

  @override
  ConsumerState<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends ConsumerState<FinanceScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final state = session.state;
    final openDate = session.clock.dateForUpcoming(state.day);
    return ListView(
      padding: const EdgeInsets.only(bottom: 170),
      children: [
        PageHeader(
          title: 'Finans',
          trailing: SoftPill(GameClock.monthNames[openDate.month - 1]),
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 12),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedPills(
                labels: const ['Özet', 'Gelir Tablosu', 'Bilanço'],
                selectedIndex: _tab,
                onChanged: (i) => setState(() => _tab = i),
              ),
              const SizedBox(height: 14),
              if (_tab == 0) ..._overview(session),
              if (_tab == 1) ..._incomeStatement(session),
              if (_tab == 2) ..._balanceSheet(session),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _overview(GameSession session) {
    final state = session.state;
    final fin = state.finance;
    final netAssets = LedgerMath.netAssets(state);
    final last = state.lastReport;
    final previous = state.reports.length >= 2 ? state.reports[state.reports.length - 2] : null;

    String changePill = 'Yeni işletme';
    if (last != null && previous != null && previous.netAssetsKurus > 0) {
      final ratio = (last.netAssetsKurus - previous.netAssetsKurus) / previous.netAssetsKurus;
      changePill = '${ratio >= 0 ? '+' : ''}${formatPercent(ratio * 100, digits: 1)} dün';
    } else if (last != null) {
      changePill = 'İlk gün';
    }

    final depositBalance = fin.balance(Accounts.deposits) + fin.balance(Accounts.interestReceivable);
    final payables = LedgerMath.payables(state);
    final loanFees = LedgerMath.loanLateFees(state);

    return [
      // Net varlık + grafik
      SoftCard(
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Net varlık', style: AppText.label),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(formatMoney(netAssets, whole: true), style: AppText.numberHero),
            ),
            const SizedBox(height: 10),
            SoftPill(changePill, icon: Icons.trending_up_rounded),
            const SizedBox(height: 16),
            PairedBarChart(points: last7DayPoints(session), height: 138),
            const SizedBox(height: 10),
            const ChartLegend(incomeLabel: 'Gelir', expenseLabel: 'Gider'),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: SoftButton(
              label: 'Kredi Al',
              icon: Icons.account_balance_outlined,
              dense: true,
              variant: SoftButtonVariant.secondary,
              onPressed: () => showLoanSheet(context),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SoftButton(
              label: 'Mevduat Aç',
              icon: Icons.savings_outlined,
              dense: true,
              variant: SoftButtonVariant.secondary,
              onPressed: () => showDepositSheet(context),
            ),
          ),
        ],
      ),
      const SizedBox(height: 14),

      // Hesaplar
      const SectionHeader(title: 'Hesaplar', margin: EdgeInsets.fromLTRB(4, 4, 4, 10)),
      SoftCard(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
        child: Column(
          children: [
            ValueRow(label: 'Kasa', value: formatMoney(fin.balance(Accounts.cash), whole: true)),
            const SoftRowDivider(vertical: 0),
            ValueRow(label: 'Stok değeri', value: formatMoney(fin.balance(Accounts.inventory), whole: true)),
            const SoftRowDivider(vertical: 0),
            ValueRow(label: 'Yoldaki mal', value: formatMoney(fin.balance(Accounts.goodsInTransit), whole: true)),
            const SoftRowDivider(vertical: 0),
            ValueRow(label: 'Vadeli mevduat', value: formatMoney(depositBalance, whole: true)),
            const SoftRowDivider(vertical: 0),
            ValueRow(label: 'Toplam varlıklar', value: formatMoney(LedgerMath.totalAssets(state), whole: true), bold: true),
          ],
        ),
      ),
      const SizedBox(height: 12),

      // Borçlar
      Row(
        children: [
          const Expanded(child: Text('Borçlar', style: AppText.cardTitle)),
          SoftPill(
            LedgerMath.totalLiabilities(state) == 0 ? 'Borçsuz' : formatMoney(LedgerMath.totalLiabilities(state), whole: true),
            background: LedgerMath.totalLiabilities(state) == 0 ? AppColors.successSoft : AppColors.dangerSoft,
            foreground: LedgerMath.totalLiabilities(state) == 0 ? AppColors.success : AppColors.danger,
          ),
        ],
      ),
      const SizedBox(height: 10),
      SoftCard(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
        child: Column(
          children: [
            ValueRow(label: 'Kredi anaparası', value: formatMoney(LedgerMath.loanPrincipal(state), whole: true)),
            const SoftRowDivider(vertical: 0),
            ValueRow(label: 'Gecikme ücretleri', value: formatMoney(loanFees, whole: true)),
            const SoftRowDivider(vertical: 0),
            ValueRow(label: 'Ödenecekler (maaş, kira, fatura)', value: formatMoney(payables, whole: true)),
            const SoftRowDivider(vertical: 0),
            ValueRow(label: 'Toplam borçlar', value: formatMoney(LedgerMath.totalLiabilities(state), whole: true), bold: true),
          ],
        ),
      ),
      const SectionHeader(title: 'Yaklaşan ödemeler'),
      _upcomingPayments(session),
      if (fin.loans.isNotEmpty || fin.deposits.isNotEmpty) ...[
        const SectionHeader(title: 'Kredi ve mevduat pozisyonları'),
        for (final loan in fin.loans) ...[_LoanCard(loan: loan, session: session, onRepay: () => _repay(loan)), const SizedBox(height: 10)],
        for (final dep in fin.deposits) ...[_DepositCard(deposit: dep, session: session, onWithdraw: () => _withdraw(dep))],
      ],
      const SectionHeader(title: 'Son işlemler'),
      _recentTransactions(session),
    ];
  }

  List<Widget> _incomeStatement(GameSession session) {
    final state = session.state;
    final clock = session.clock;
    final openDate = clock.dateForUpcoming(state.day);
    final refDate = state.reports.isNotEmpty ? clock.dateForDayNumber(state.reports.last.day) : openDate;
    final monthReports = state.reports.where((r) {
      final d = clock.dateForDayNumber(r.day);
      return d.year == refDate.year && d.month == refDate.month;
    }).toList();
    final summary = monthReports.isEmpty
        ? null
        : buildPeriodSummary(reports: monthReports, fromDay: monthReports.first.day, toDay: monthReports.last.day);
    final revenue = summary?.revenueKurus ?? 0;
    final cogs = summary?.cogsKurus ?? 0;
    final gross = revenue - cogs;
    int value(int? v) => v ?? 0;

    return [
      Row(
        children: [
          Expanded(child: Text('${GameClock.monthNames[refDate.month - 1]} ${refDate.year} gelir tablosu', style: AppText.cardTitle)),
          if (monthReports.isNotEmpty) SoftPill('${monthReports.length} gün'),
        ],
      ),
      const SizedBox(height: 4),
      const Text('Tahakkuk esasına göre; komut harcamaları bir sonraki gün raporuna yansır.', style: AppText.small),
      const SizedBox(height: 10),
      SoftCard(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
        child: Column(
          children: [
            ValueRow(label: 'Satış geliri', value: formatMoney(revenue, whole: true), valueColor: AppColors.success),
            const SoftRowDivider(vertical: 0),
            ValueRow(label: 'Satılan malın maliyeti', value: '−${formatMoney(cogs, whole: true)}'),
            const SoftRowDivider(vertical: 0),
            ValueRow(label: 'Brüt kâr', value: formatMoney(gross, whole: true), bold: true),
          ],
        ),
      ),
      const SizedBox(height: 12),
      SoftCard(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
        child: Column(
          children: [
            ValueRow(label: 'Personel gideri', value: '−${formatMoney(value(summary?.salaryKurus), whole: true)}'),
            const SoftRowDivider(vertical: 0),
            ValueRow(label: 'Kira gideri', value: '−${formatMoney(value(summary?.rentKurus), whole: true)}'),
            const SoftRowDivider(vertical: 0),
            ValueRow(label: 'Fatura gideri', value: '−${formatMoney(value(summary?.utilitiesKurus), whole: true)}'),
            const SoftRowDivider(vertical: 0),
            ValueRow(label: 'Diğer işletme gideri', value: '−${formatMoney(value(summary?.otherExpenseKurus), whole: true)}'),
            const SoftRowDivider(vertical: 0),
            ValueRow(label: 'Kıdem tazminatı', value: '−${formatMoney(value(summary?.severanceKurus), whole: true)}'),
            const SoftRowDivider(vertical: 0),
            ValueRow(label: 'Faiz gideri', value: '−${formatMoney(value(summary?.interestExpenseKurus), whole: true)}'),
            const SoftRowDivider(vertical: 0),
            ValueRow(label: 'Gecikme ve ücret gideri', value: '−${formatMoney(value(summary?.feeExpenseKurus), whole: true)}'),
            const SoftRowDivider(vertical: 0),
            ValueRow(label: 'Faiz geliri', value: '+${formatMoney(value(summary?.interestIncomeKurus), whole: true)}', valueColor: AppColors.success),
            const SoftRowDivider(vertical: 0),
            ValueRow(
              label: 'Net kâr',
              value: formatSignedMoney(summary?.netProfitKurus ?? 0),
              bold: true,
              valueColor: (summary?.netProfitKurus ?? 0) >= 0 ? AppColors.primary : AppColors.danger,
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _balanceSheet(GameSession session) {
    final state = session.state;
    final fin = state.finance;
    final totalEquity = LedgerMath.totalEquity(state);
    final balanced = LedgerMath.netAssets(state) == totalEquity;
    return [
      SoftCard(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Bilanço eşitliği', style: AppText.bodyStrong),
                  SizedBox(height: 2),
                  Text('Varlıklar = Borçlar + Özkaynak', style: AppText.small),
                ],
              ),
            ),
            SoftPill(
              balanced ? 'Dengeli' : 'Kontrol et',
              background: balanced ? AppColors.successSoft : AppColors.dangerSoft,
              foreground: balanced ? AppColors.success : AppColors.danger,
              icon: balanced ? Icons.check_circle_outline_rounded : Icons.error_outline_rounded,
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      _BalanceGroup(
        title: 'Varlıklar',
        total: LedgerMath.totalAssets(state),
        rows: [
          ('Kasa', fin.balance(Accounts.cash)),
          ('Stok değeri', fin.balance(Accounts.inventory)),
          ('Yoldaki mal', fin.balance(Accounts.goodsInTransit)),
          ('Vadeli mevduat', fin.balance(Accounts.deposits)),
          ('Faiz alacağı', fin.balance(Accounts.interestReceivable)),
        ],
      ),
      const SizedBox(height: 12),
      _BalanceGroup(
        title: 'Borçlar',
        total: LedgerMath.totalLiabilities(state),
        rows: [
          ('Kredi anaparası', -fin.balance(Accounts.loanPrincipal)),
          ('Gecikme ücretleri', -fin.balance(Accounts.lateFees)),
          ('Ödenecek maaşlar', -fin.balance(Accounts.wagesPayable)),
          ('Ödenecek kira', -fin.balance(Accounts.rentPayable)),
          ('Ödenecek faturalar', -fin.balance(Accounts.utilitiesPayable)),
          ('Diğer ödenecekler', -fin.balance(Accounts.otherPayable)),
        ],
      ),
      const SizedBox(height: 12),
      _BalanceGroup(
        title: 'Özkaynak',
        total: totalEquity,
        rows: [
          ('Sermaye', -fin.balance(Accounts.capital)),
          ('Birikmiş kâr / zarar', LedgerMath.retainedProfit(state)),
        ],
      ),
    ];
  }

  Widget _upcomingPayments(GameSession session) {
    final content = session.content;
    final state = session.state;
    final clock = session.clock;
    final b = content.balance;
    final openDate = clock.dateForUpcoming(state.day);
    final items = <_UpcomingItem>[];

    final payables = LedgerMath.payables(state);
    if (payables > 0) {
      final payday = openDate.day <= b.payDay
          ? DateTime.utc(openDate.year, openDate.month, b.payDay)
          : DateTime.utc(openDate.year, openDate.month + 1, b.payDay);
      final today = DateTime.utc(openDate.year, openDate.month, openDate.day);
      final days = payday.difference(today).inDays;
      items.add(_UpcomingItem(
        dateLabel: '${payday.day} ${GameClock.monthNames[payday.month - 1].substring(0, 3)}',
        title: 'Maaş, kira ve faturalar',
        subtitle: 'Ödeme günü',
        amountKurus: payables,
        pill: days <= 0 ? 'Bugün' : '$days gün',
      ));
    }
    for (final loan in state.finance.loans) {
      final days = loan.nextDueDay - state.day;
      final overdue = days <= 0;
      items.add(_UpcomingItem(
        dateLabel: 'Gün ${loan.nextDueDay}',
        title: '${content.bankName(loan.bankId)} taksiti',
        subtitle: overdue ? 'Gecikmiş taksit' : 'Kalan ${loan.remainingInstallments} taksit',
        amountKurus: overdue ? loan.totalOutstandingKurus : loan.installmentKurus,
        pill: overdue ? 'Gecikti' : (days == 1 ? 'Yarın' : '$days gün'),
        danger: overdue,
      ));
    }

    if (items.isEmpty) {
      return SoftCard(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        child: Row(
          children: [
            const Icon(Icons.event_available_rounded, color: AppColors.success, size: 21),
            const SizedBox(width: 10),
            const Expanded(child: Text('Yakın vadede planlı ödeme yok.', style: AppText.meta)),
          ],
        ),
      );
    }
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(18, 6, 16, 6),
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SoftRowDivider(vertical: 0),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  SizedBox(
                    width: 56,
                    child: Text(items[i].dateLabel, style: AppText.small.copyWith(fontWeight: FontWeight.w700, color: items[i].danger ? AppColors.danger : AppColors.textSecondary)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(items[i].title, style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 2),
                        Text(items[i].subtitle, style: AppText.small),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(formatMoney(items[i].amountKurus, whole: true), style: AppText.bodyStrong),
                      const SizedBox(height: 3),
                      SoftPill(
                        items[i].pill,
                        background: items[i].danger ? AppColors.dangerSoft : AppColors.primarySoft,
                        foreground: items[i].danger ? AppColors.danger : AppColors.primary,
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        fontSize: 11,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _recentTransactions(GameSession session) {
    final txs = session.state.finance.recentTransactions.take(15).toList();
    if (txs.isEmpty) {
      return const SoftCard(
        padding: EdgeInsets.all(16),
        child: SoftEmptyState(icon: Icons.receipt_long_outlined, title: 'Henüz işlem yok', body: 'Sipariş, satış ve ödemeler burada listelenir.'),
      );
    }
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      child: Column(
        children: [
          for (var i = 0; i < txs.length; i++) ...[
            if (i > 0) const SoftRowDivider(vertical: 0),
            _TxRow(tx: txs[i]),
          ],
        ],
      ),
    );
  }

  Future<void> _repay(Loan loan) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Kredi erken kapatılsın mı?',
      body: '${widget.session.content.bankName(loan.bankId)} kredisi için kalan anapara ve varsa gecikme ücreti olan ${formatMoney(loan.totalOutstandingKurus, whole: true)} kasandan ödenecek.',
      confirmLabel: 'Kapat',
    );
    if (!ok || !mounted) return;
    final result = await ref.read(gameSessionProvider.notifier).repayLoan(loan.id);
    if (!mounted) return;
    showAppSnack(context, result.message, error: !result.ok);
  }

  Future<void> _withdraw(Deposit deposit) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Mevduat erken bozdurulsun mu?',
      body: '${formatMoney(deposit.principalKurus, whole: true)} anapara kasaya dönecek; tahakkuk etmiş ${formatMoney(deposit.accruedInterestKurus, whole: true)} faiz kaybedilecek.',
      confirmLabel: 'Bozdur',
      danger: true,
    );
    if (!ok || !mounted) return;
    final result = await ref.read(gameSessionProvider.notifier).withdrawDeposit(deposit.id);
    if (!mounted) return;
    showAppSnack(context, result.message, error: !result.ok);
  }
}

class _UpcomingItem {
  _UpcomingItem({
    required this.dateLabel,
    required this.title,
    required this.subtitle,
    required this.amountKurus,
    required this.pill,
    this.danger = false,
  });

  final String dateLabel;
  final String title;
  final String subtitle;
  final int amountKurus;
  final String pill;
  final bool danger;
}

class _BalanceGroup extends StatelessWidget {
  const _BalanceGroup({required this.title, required this.total, required this.rows});

  final String title;
  final int total;
  final List<(String, int)> rows;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(title, style: AppText.cardTitle)),
              Text(formatMoney(total, whole: true), style: AppText.numberSmall),
            ],
          ),
          const SizedBox(height: 4),
          for (final row in rows) ValueRow(label: row.$1, value: formatMoney(row.$2, whole: true)),
        ],
      ),
    );
  }
}

class _LoanCard extends StatelessWidget {
  const _LoanCard({required this.loan, required this.session, required this.onRepay});

  final Loan loan;
  final GameSession session;
  final VoidCallback onRepay;

  @override
  Widget build(BuildContext context) {
    final progress = loan.principalKurus <= 0 ? 1.0 : 1 - (loan.outstandingPrincipalKurus / loan.principalKurus);
    final days = loan.nextDueDay - session.state.day;
    final overdue = days <= 0;
    return SoftCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(color: AppColors.dangerSoft, borderRadius: BorderRadius.circular(14)),
                child: const Icon(Icons.account_balance_outlined, color: AppColors.danger, size: 21),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${session.content.bankName(loan.bankId)} kredisi', style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 2),
                    Text('${formatRateBps(loan.annualRateBps)} yıllık  ·  ${loan.termMonths} ay', style: AppText.small),
                  ],
                ),
              ),
              SoftPill(
                overdue ? 'Gecikmiş' : 'Gün ${loan.nextDueDay}',
                background: overdue ? AppColors.dangerSoft : AppColors.primarySoft,
                foreground: overdue ? AppColors.danger : AppColors.primary,
              ),
            ],
          ),
          const SizedBox(height: 14),
          ProgressStat(
            label: 'Kalan anapara',
            progress: progress,
            valueText: '%${(progress * 100).clamp(0, 100).round()} ödendi',
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _TinyStat(label: 'Kalan borç', value: formatMoney(loan.totalOutstandingKurus, whole: true))),
              const SizedBox(width: 8),
              Expanded(child: _TinyStat(label: 'Aylık taksit', value: formatMoney(loan.installmentKurus, whole: true))),
              const SizedBox(width: 8),
              Expanded(child: _TinyStat(label: 'Kalan taksit', value: '${loan.remainingInstallments}')),
            ],
          ),
          const SizedBox(height: 12),
          SoftButton(label: 'Erken Kapat', variant: SoftButtonVariant.danger, dense: true, onPressed: onRepay),
        ],
      ),
    );
  }
}

class _DepositCard extends StatelessWidget {
  const _DepositCard({required this.deposit, required this.session, required this.onWithdraw});

  final Deposit deposit;
  final GameSession session;
  final VoidCallback onWithdraw;

  @override
  Widget build(BuildContext context) {
    final daysLeft = deposit.maturityDay - session.state.day;
    return SoftCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(14)),
                child: const Icon(Icons.savings_outlined, color: AppColors.primary, size: 21),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${session.content.bankName(deposit.bankId)} mevduatı', style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 2),
                    Text('${formatRateBps(deposit.annualRateBps)} yıllık  ·  ${formatMoney(deposit.principalKurus, whole: true)}', style: AppText.small),
                  ],
                ),
              ),
              SoftPill(daysLeft <= 0 ? 'Bugün döner' : '$daysLeft gün'),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _TinyStat(label: 'Tahakkuk eden faiz', value: '+${formatMoney(deposit.accruedInterestKurus, whole: true)}')),
              const SizedBox(width: 8),
              Expanded(child: _TinyStat(label: 'Vade günü', value: 'Gün ${deposit.maturityDay}')),
            ],
          ),
          const SizedBox(height: 12),
          SoftButton(label: 'Erken Bozdur', variant: SoftButtonVariant.danger, dense: true, onPressed: onWithdraw),
        ],
      ),
    );
  }
}

class _TinyStat extends StatelessWidget {
  const _TinyStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(color: AppColors.surfaceMuted, borderRadius: BorderRadius.circular(14)),
      child: Column(
        children: [
          FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: AppText.numberSmall.copyWith(fontSize: 14))),
          const SizedBox(height: 3),
          Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w500, color: AppColors.textSecondary), maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}

class _TxRow extends StatelessWidget {
  const _TxRow({required this.tx});

  final LedgerTx tx;

  @override
  Widget build(BuildContext context) {
    final delta = tx.cashDeltaKurus;
    final isIncome = delta > 0;
    final icon = _iconFor(tx.type);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: AppColors.surfaceMuted, borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, size: 18, color: AppColors.primary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tx.description, style: AppText.body.copyWith(fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text('Gün ${tx.day}  ·  ${_labelFor(tx.type)}', style: AppText.small, maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (delta == 0)
            const SoftPill.neutral('Tahakkuk', fontSize: 11, padding: EdgeInsets.symmetric(horizontal: 9, vertical: 5))
          else
            Text(
              formatSignedMoney(delta, whole: true),
              style: AppText.bodyStrong.copyWith(color: isIncome ? AppColors.success : AppColors.text),
            ),
        ],
      ),
    );
  }

  static IconData _iconFor(String type) {
    if (type.startsWith('sale') || type == 'cogs') return Icons.point_of_sale_rounded;
    if (type.startsWith('purchase') || type.startsWith('goods')) return Icons.local_shipping_outlined;
    if (type.startsWith('deposit')) return Icons.savings_outlined;
    if (type.startsWith('loan') || type == 'late_fee') return Icons.account_balance_outlined;
    if (type.startsWith('salary') || type == 'severance') return Icons.badge_outlined;
    if (type == 'payment') return Icons.payments_outlined;
    return Icons.receipt_long_outlined;
  }

  static String _labelFor(String type) {
    const labels = {
      'sale': 'Satış',
      'cogs': 'Satış maliyeti',
      'purchase_order': 'Sipariş',
      'goods_receipt': 'Teslimat',
      'salary_accrual': 'Maaş tahakkuku',
      'rent_accrual': 'Kira tahakkuku',
      'utilities_accrual': 'Fatura tahakkuku',
      'other_accrual': 'Diğer gider tahakkuku',
      'payment': 'Ödeme',
      'severance': 'Kıdem tazminatı',
      'loan_draw': 'Kredi kullanımı',
      'loan_payment': 'Kredi taksiti',
      'loan_repay': 'Kredi kapatma',
      'late_fee': 'Gecikme ücreti',
      'deposit_open': 'Mevduat açılışı',
      'deposit_interest': 'Faiz tahakkuku',
      'deposit_maturity': 'Mevduat dönüşü',
      'deposit_withdraw': 'Mevduat bozdurma',
    };
    return labels[type] ?? type;
  }
}
