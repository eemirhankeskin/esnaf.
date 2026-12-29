import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/providers.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/content/content_models.dart';
import '../../domain/finance/ledger.dart';
import '../shared/soft_widgets.dart';

Future<void> showLoanSheet(BuildContext context) {
  return showSoftSheet<void>(context: context, builder: (_) => const _LoanSheet());
}

Future<void> showDepositSheet(BuildContext context) {
  return showSoftSheet<void>(context: context, builder: (_) => const _DepositSheet());
}

class _LoanSheet extends ConsumerStatefulWidget {
  const _LoanSheet();

  @override
  ConsumerState<_LoanSheet> createState() => _LoanSheetState();
}

class _LoanSheetState extends ConsumerState<_LoanSheet> {
  String? _bankId;
  int? _term;
  int? _amount;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final content = session.content;
    final b = content.balance;
    final state = session.state;
    final limit = LedgerMath.availableLoanLimit(state, content);
    final bank = content.banksById[_bankId] ?? content.banks.first;
    final term = _term ?? (b.loanTermsMonths.length > 1 ? b.loanTermsMonths[1] : b.loanTermsMonths.first);

    if (limit < b.loanMinKurus) {
      return SoftSheetBody(
        title: 'Kredi Al',
        subtitle: 'Kullanılabilir kredi limitin şu an yetersiz.',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SoftCard(
              padding: EdgeInsets.all(16),
              child: SoftEmptyState(
                icon: Icons.account_balance_outlined,
                title: 'Kredi limiti yok',
                body: 'Özkaynak ve kârlılık arttıkça kullanılabilir limit yükselir. Gecikmiş taksitler limiti azaltır.',
              ),
            ),
            const SizedBox(height: 12),
            ValueRow(label: 'Kullanılabilir limit', value: formatMoney(limit, whole: true), bold: true),
            SoftButton(label: 'Kapat', variant: SoftButtonVariant.secondary, onPressed: () => Navigator.of(context).pop(), expand: true),
          ],
        ),
      );
    }

    final step = b.loanStepKurus;
    final int maxAmount = ((limit ~/ step) * step).toInt();
    final int defaultAmount = maxAmount < (b.loanMinKurus * 2) ? maxAmount : (b.loanMinKurus * 2);
    final int amount = (_amount ?? defaultAmount).clamp(b.loanMinKurus, maxAmount).toInt();
    final monthly = LedgerMath.monthlyInstallment(amount, bank.loanRateBps, term);
    final total = monthly * term;
    final divisions = ((maxAmount - b.loanMinKurus) / step).round();

    return SoftSheetBody(
      title: 'Kredi Al',
      subtitle: 'Taksitler vadesi geldiğinde kasadan otomatik tahsil edilir.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Banka', style: AppText.label),
          const SizedBox(height: 8),
          for (final item in content.banks) ...[
            _BankOption(
              bank: item,
              selected: item.id == bank.id,
              rateLabel: '${formatRateBps(item.loanRateBps)} yıllık faiz',
              trailingIcon: Icons.credit_score_outlined,
              onTap: () => setState(() => _bankId = item.id),
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              const Expanded(child: Text('Kredi tutarı', style: AppText.label)),
              Text('Limit ${formatMoney(maxAmount, whole: true)}', style: AppText.small),
            ],
          ),
          const SizedBox(height: 4),
          Text(formatMoney(amount, whole: true), style: AppText.numberHero),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: AppColors.primary,
              inactiveTrackColor: AppColors.primarySoft,
              thumbColor: AppColors.primary,
              overlayColor: AppColors.primary.withValues(alpha: 0.12),
              trackHeight: 6,
            ),
            child: Slider(
              value: amount.toDouble(),
              min: b.loanMinKurus.toDouble(),
              max: maxAmount.toDouble(),
              divisions: divisions == 0 ? null : divisions,
              onChanged: divisions == 0
                  ? null
                  : (v) => setState(() => _amount = ((v / step).round() * step).clamp(b.loanMinKurus, maxAmount).toInt()),
            ),
          ),
          const SizedBox(height: 6),
          const Text('Vade', style: AppText.label),
          const SizedBox(height: 8),
          SegmentedPills(
            labels: [for (final t in b.loanTermsMonths) '$t ay'],
            selectedIndex: b.loanTermsMonths.indexOf(term),
            onChanged: (i) => setState(() => _term = b.loanTermsMonths[i]),
          ),
          const SizedBox(height: 16),
          _PreviewBox(
            rows: [
              ('Aylık taksit', formatMoney(monthly, whole: true)),
              ('Toplam geri ödeme', '≈ ${formatMoney(total, whole: true)}'),
              ('Toplam faiz', '≈ ${formatMoney(total - amount, whole: true)}'),
            ],
          ),
          const SizedBox(height: 16),
          SoftButton(
            label: 'Krediyi Kullan',
            icon: Icons.account_balance_wallet_outlined,
            busy: _busy,
            onPressed: _busy ? null : () => _submit(bank, amount, term),
            expand: true,
          ),
          const SizedBox(height: 6),
          const Text('Son taksit yuvarlama nedeniyle birkaç kuruş farklı olabilir.', style: AppText.small, textAlign: TextAlign.center),
        ],
      ),
    );
  }

  Future<void> _submit(BankDef bank, int amount, int term) async {
    setState(() => _busy = true);
    final result = await ref.read(gameSessionProvider.notifier).takeLoan(bank.id, amount, term);
    if (!mounted) return;
    setState(() => _busy = false);
    if (result.ok) {
      showAppSnack(context, result.message);
      Navigator.of(context).pop();
    } else {
      await showMessageDialog(context, title: 'Kredi kullanılamadı', body: result.message);
    }
  }
}

class _DepositSheet extends ConsumerStatefulWidget {
  const _DepositSheet();

  @override
  ConsumerState<_DepositSheet> createState() => _DepositSheetState();
}

class _DepositSheetState extends ConsumerState<_DepositSheet> {
  String? _bankId;
  int? _term;
  int? _amount;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final content = session.content;
    final b = content.balance;
    final state = session.state;
    final cash = LedgerMath.cash(state);
    final bank = content.banksById[_bankId] ?? content.banks.first;
    final term = _term ?? (b.depositTermsDays.length > 1 ? b.depositTermsDays[1] : b.depositTermsDays.first);

    if (cash < b.depositMinKurus) {
      return SoftSheetBody(
        title: 'Mevduat Aç',
        subtitle: 'Vadeli mevduat için kasada yeterli nakit yok.',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SoftCard(
              padding: EdgeInsets.all(16),
              child: SoftEmptyState(
                icon: Icons.savings_outlined,
                title: 'Yetersiz nakit',
                body: 'En az 5.000 ₺ ile vadeli mevduat açabilirsin. Önce satış yap veya giderlerini kontrol et.',
              ),
            ),
            ValueRow(label: 'Kullanılabilir nakit', value: formatMoney(cash, whole: true), bold: true),
            SoftButton(label: 'Kapat', variant: SoftButtonVariant.secondary, onPressed: () => Navigator.of(context).pop(), expand: true),
          ],
        ),
      );
    }

    final step = b.depositStepKurus;
    final int maxAmount = ((cash ~/ step) * step).toInt();
    final int half = (((cash ~/ 2) ~/ step) * step).toInt();
    final int defaultAmount = half < b.depositMinKurus ? b.depositMinKurus : half;
    final int amount = (_amount ?? defaultAmount).clamp(b.depositMinKurus, maxAmount).toInt();
    final interest = LedgerMath.depositInterest(amount, bank.depositRateBps, term);
    final daily = LedgerMath.depositDailyInterest(amount, bank.depositRateBps);
    final divisions = ((maxAmount - b.depositMinKurus) / step).round();

    return SoftSheetBody(
      title: 'Mevduat Aç',
      subtitle: 'Vade sonunda anapara ve faiz otomatik olarak kasaya döner.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Banka', style: AppText.label),
          const SizedBox(height: 8),
          for (final item in content.banks) ...[
            _BankOption(
              bank: item,
              selected: item.id == bank.id,
              rateLabel: '${formatRateBps(item.depositRateBps)} yıllık faiz',
              trailingIcon: Icons.savings_outlined,
              onTap: () => setState(() => _bankId = item.id),
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              const Expanded(child: Text('Mevduat tutarı', style: AppText.label)),
              Text('Nakit ${formatMoney(maxAmount, whole: true)}', style: AppText.small),
            ],
          ),
          const SizedBox(height: 4),
          Text(formatMoney(amount, whole: true), style: AppText.numberHero),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: AppColors.primary,
              inactiveTrackColor: AppColors.primarySoft,
              thumbColor: AppColors.primary,
              overlayColor: AppColors.primary.withValues(alpha: 0.12),
              trackHeight: 6,
            ),
            child: Slider(
              value: amount.toDouble(),
              min: b.depositMinKurus.toDouble(),
              max: maxAmount.toDouble(),
              divisions: divisions == 0 ? null : divisions,
              onChanged: divisions == 0
                  ? null
                  : (v) => setState(() => _amount = ((v / step).round() * step).clamp(b.depositMinKurus, maxAmount).toInt()),
            ),
          ),
          const SizedBox(height: 6),
          const Text('Vade', style: AppText.label),
          const SizedBox(height: 8),
          SegmentedPills(
            labels: [for (final t in b.depositTermsDays) '$t gün'],
            selectedIndex: b.depositTermsDays.indexOf(term),
            onChanged: (i) => setState(() => _term = b.depositTermsDays[i]),
          ),
          const SizedBox(height: 16),
          _PreviewBox(
            rows: [
              ('Günlük faiz tahmini', formatMoney(daily, whole: true)),
              ('Vade sonu faiz', '+${formatMoney(interest, whole: true)}'),
              ('Vade sonu toplam', formatMoney(amount + interest, whole: true)),
            ],
          ),
          const SizedBox(height: 16),
          SoftButton(
            label: 'Mevduatı Aç',
            icon: Icons.savings_outlined,
            busy: _busy,
            onPressed: _busy ? null : () => _submit(bank, amount, term),
            expand: true,
          ),
          const SizedBox(height: 6),
          const Text('Erken bozulursa tahakkuk etmiş faiz kaybedilir.', style: AppText.small, textAlign: TextAlign.center),
        ],
      ),
    );
  }

  Future<void> _submit(BankDef bank, int amount, int term) async {
    setState(() => _busy = true);
    final result = await ref.read(gameSessionProvider.notifier).openDeposit(bank.id, amount, term);
    if (!mounted) return;
    setState(() => _busy = false);
    if (result.ok) {
      showAppSnack(context, result.message);
      Navigator.of(context).pop();
    } else {
      await showMessageDialog(context, title: 'Mevduat açılamadı', body: result.message);
    }
  }
}

class _BankOption extends StatelessWidget {
  const _BankOption({
    required this.bank,
    required this.selected,
    required this.rateLabel,
    required this.trailingIcon,
    required this.onTap,
  });

  final BankDef bank;
  final bool selected;
  final String rateLabel;
  final IconData trailingIcon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: selected ? AppColors.primarySoft : AppColors.surfaceMuted,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? AppColors.primary : Colors.transparent, width: 1.4),
        ),
        child: Row(
          children: [
            Icon(trailingIcon, size: 21, color: selected ? AppColors.primary : AppColors.textSecondary),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(bank.name, style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Text(bank.description, style: AppText.small, maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            const SizedBox(width: 8),
            SoftPill(rateLabel, background: selected ? AppColors.surface : AppColors.primarySoft, fontSize: 11, padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6)),
          ],
        ),
      ),
    );
  }
}

class _PreviewBox extends StatelessWidget {
  const _PreviewBox({required this.rows});

  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(color: AppColors.surfaceMuted, borderRadius: BorderRadius.circular(20)),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const SoftRowDivider(vertical: 0),
            ValueRow(label: rows[i].$1, value: rows[i].$2, bold: i == rows.length - 1),
          ],
        ],
      ),
    );
  }
}
