import 'package:flutter/material.dart';

import '../../application/session/game_session.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/entities/finance.dart';
import '../../domain/finance/bank_math.dart';
import '../shared/soft_widgets.dart';
import 'bank_style.dart';

List<Widget> buildBankingTab({
  required GameSession session,
  required ValueChanged<String> onOpenBank,
  required Future<void> Function(Loan loan) onRepayLoan,
  required Future<void> Function(Deposit deposit) onWithdrawDeposit,
}) {
  final content = session.content;
  final state = session.state;

  return [
    _CreditScoreCard(session: session),
    const SectionHeader(title: 'Bankalarım'),
    for (final bank in content.banks)
      BankCardVisual(
        bank: bank,
        hasAccount: state.banking.hasAccount(bank.id),
        balanceKurus: state.banking.demandOf(bank.id),
        relationshipText: _relationshipText(state.banking.relationships[bank.id]),
        posActive: state.banking.posBankId == bank.id,
        onTap: () => onOpenBank(bank.id),
      ),
    const SizedBox(height: 2),
    const SectionHeader(title: 'POS yönetimi', margin: EdgeInsets.fromLTRB(4, 8, 4, 10)),
    _PosSummaryCard(session: session, onOpenBank: onOpenBank),
    if (state.finance.loans.isNotEmpty) ...[
      const SectionHeader(title: 'Kredilerim'),
      for (final loan in state.finance.loans) ...[
        LoanPositionCard(loan: loan, session: session, onRepay: () => onRepayLoan(loan)),
        const SizedBox(height: 10),
      ],
    ],
    if (state.finance.deposits.isNotEmpty) ...[
      const SectionHeader(title: 'Vadeli mevduatlarım'),
      for (final deposit in state.finance.deposits) ...[
        DepositPositionCard(deposit: deposit, session: session, onWithdraw: () => onWithdrawDeposit(deposit)),
        const SizedBox(height: 10),
      ],
    ],
    ..._bankTransactions(session),
  ];
}

String _relationshipText(dynamic rel) {
  if (rel == null) return 'İlişki yok · 0 puan';
  final level = rel.level as int;
  final points = rel.points as int;
  return 'Seviye $level / 5 · $points ilişki puanı';
}

class _CreditScoreCard extends StatelessWidget {
  const _CreditScoreCard({required this.session});
  final GameSession session;

  @override
  Widget build(BuildContext context) {
    final state = session.state;
    final content = session.content;
    final score = state.finance.creditScore;
    final label = BankMath.creditRatingLabel(score);
    final color = score < 800
        ? AppColors.danger
        : (score < 1100 ? AppColors.warning : (score < 1500 ? AppColors.primary : AppColors.success));
    final target = BankMath.creditScoreTarget(state, content);
    final premium = BankMath.riskPremiumBps(score);

    return SoftCard(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Kredi notun', style: AppText.label),
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text('$score', style: AppText.numberHero.copyWith(fontSize: 38, color: color)),
                        const SizedBox(width: 5),
                        Text('/ 1900', style: AppText.meta.copyWith(fontWeight: FontWeight.w700)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SoftPill(label, background: color.withValues(alpha: 0.13), foreground: color, icon: Icons.shield_outlined),
                  ],
                ),
              ),
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(16)),
                child: Icon(Icons.credit_score_rounded, color: color, size: 24),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: (score / 1900).clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor: const Color(0xFFE1E8F3),
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: Text('Risk primi: ${premium >= 0 ? '+' : ''}${formatRateBps(premium)}', style: AppText.small)),
              Text('Hedef puan: $target', style: AppText.small.copyWith(fontWeight: FontWeight.w700, color: AppColors.text)),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Not; borçluluk oranı, kârlılık, nakit tamponu, faaliyet süresi ve ödeme geçmişine göre her gün güncellenir. Banka ilişkileri ayrı tutulur.',
            style: AppText.small,
          ),
        ],
      ),
    );
  }
}

class _PosSummaryCard extends StatelessWidget {
  const _PosSummaryCard({required this.session, required this.onOpenBank});
  final GameSession session;
  final ValueChanged<String> onOpenBank;

  @override
  Widget build(BuildContext context) {
    final state = session.state;
    final content = session.content;
    final bank = state.banking.posBankId == null ? null : content.banksById[state.banking.posBankId];
    if (bank == null) {
      final eligible = state.banking.demandBalances.keys.where(content.banksById.containsKey).length;
      return SoftCard(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.point_of_sale_rounded, color: AppColors.primary, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Aktif POS yok', style: AppText.bodyStrong),
                  const SizedBox(height: 3),
                  Text(
                    eligible == 0
                        ? 'Önce bir bankada vadesiz hesap aç, ardından banka detayından POS başvurusu yap.'
                        : 'Kartlı satışlardan komisyon kesilir ama daha fazla müşteri alışveriş yapabilir. Banka detayından POS başvurusu yap.',
                    style: AppText.small,
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    final commission = BankMath.posCommissionBps(state, bank);
    final pending = state.banking.pendingCardSettlements;
    return SoftCard(
      onTap: () => onOpenBank(bank.id),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              BankLogo(bank: bank, size: 40),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${bank.name} POS', style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 2),
                    Text(
                      'Komisyon ${formatRateBps(commission)} · ${bank.posSettlementDays == 0 ? 'aynı gün' : '${bank.posSettlementDays} gün sonra'} hesaba geçer',
                      style: AppText.small,
                    ),
                  ],
                ),
              ),
              const SoftPill.success('Aktif', fontSize: 11),
            ],
          ),
          const SoftRowDivider(vertical: 12),
          BankFactRow(label: 'Bekleyen POS tahsilatı', value: '${formatMoney(state.banking.pendingPosNetKurus, whole: true)} (${pending.length} satış)'),
          BankFactRow(label: 'Aylık kullanım ücreti', value: bank.posMonthlyFeeKurus == 0 ? 'Ücretsiz' : formatMoney(bank.posMonthlyFeeKurus, whole: true)),
          BankFactRow(label: 'Vadesiz hesap bakiyesi', value: formatMoney(state.banking.demandOf(bank.id), whole: true)),
        ],
      ),
    );
  }
}

class LoanPositionCard extends StatelessWidget {
  const LoanPositionCard({super.key, required this.loan, required this.session, required this.onRepay});

  final Loan loan;
  final GameSession session;
  final VoidCallback onRepay;

  @override
  Widget build(BuildContext context) {
    final progress = loan.principalKurus <= 0 ? 1.0 : 1 - (loan.outstandingPrincipalKurus / loan.principalKurus);
    final days = loan.nextDueDay - session.state.day;
    final overdue = days <= 0;
    final bank = session.content.banksById[loan.bankId];
    return SoftCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (bank != null) BankLogo(bank: bank, size: 40),
              const SizedBox(width: 10),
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
                overdue ? 'Gecikmiş' : session.clock.shortDateForDayNumber(loan.nextDueDay),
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

class DepositPositionCard extends StatelessWidget {
  const DepositPositionCard({super.key, required this.deposit, required this.session, required this.onWithdraw});

  final Deposit deposit;
  final GameSession session;
  final VoidCallback onWithdraw;

  @override
  Widget build(BuildContext context) {
    final daysLeft = deposit.maturityDay - session.state.day;
    final bank = session.content.banksById[deposit.bankId];
    return SoftCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (bank != null) BankLogo(bank: bank, size: 40),
              const SizedBox(width: 10),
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
              Expanded(child: _TinyStat(label: 'Vade tarihi', value: session.clock.shortDateForDayNumber(deposit.maturityDay))),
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

List<Widget> _bankTransactions(GameSession session) {
  final txs = session.state.finance.recentTransactions
      .where((t) =>
          t.type.startsWith('pos_') ||
          t.type.startsWith('bank_') ||
          t.type.startsWith('loan_') ||
          t.type.startsWith('deposit_') ||
          t.type == 'late_fee')
      .take(10)
      .toList();
  if (txs.isEmpty) return const [];
  return [
    const SectionHeader(title: 'Banka işlem geçmişi'),
    SoftCard(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      child: Column(
        children: [
          for (var i = 0; i < txs.length; i++) ...[
            if (i > 0) const SoftRowDivider(vertical: 0),
            _BankTxRow(tx: txs[i], dateLabel: session.clock.shortDateForDayNumber(txs[i].day)),
          ],
        ],
      ),
    ),
  ];
}

class _BankTxRow extends StatelessWidget {
  const _BankTxRow({required this.tx, required this.dateLabel});
  final LedgerTx tx;
  final String dateLabel;

  @override
  Widget build(BuildContext context) {
    final delta = tx.cashDeltaKurus;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tx.description, style: AppText.body.copyWith(fontWeight: FontWeight.w600, fontSize: 14), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(dateLabel, style: AppText.small),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (delta == 0)
            const Text('Tahakkuk', style: AppText.small)
          else
            Text(
              formatSignedMoney(delta, whole: true),
              style: AppText.bodyStrong.copyWith(color: delta > 0 ? AppColors.success : AppColors.text, fontSize: 14),
            ),
        ],
      ),
    );
  }
}
