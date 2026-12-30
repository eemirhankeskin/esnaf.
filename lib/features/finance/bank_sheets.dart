import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/providers.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/content/content_models.dart';
import '../../domain/finance/bank_math.dart';
import '../../domain/finance/ledger.dart';
import '../banking/emek_loan_sheet.dart';
import '../banking/netpara_loan_sheet.dart';
import '../banking/tarim_loan_sheet.dart';
import '../shared/soft_widgets.dart';
import 'bank_style.dart';

Future<void> showLoanSheet(BuildContext context, {String? bankId}) {
  return showSoftSheet<void>(
    context: context,
    builder: (_) => switch (bankId) {
      'bank_tarim' => const TarimLoanSheet(bankId: 'bank_tarim'),
      'bank_netpara' => const NetParaLoanSheet(bankId: 'bank_netpara'),
      'bank_emek' => const EmekLoanSheet(bankId: 'bank_emek'),
      _ => const _LoanSheet(),
    },
  );
}

Future<void> showDepositSheet(BuildContext context, {String? bankId}) {
  return showSoftSheet<void>(context: context, builder: (_) => _DepositSheet(bankId: bankId));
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
  void initState() {
    super.initState();
    _bankId = ref.read(gameContentProvider).valueOrNull?.banks.first.id;
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final content = session.content;
    final b = content.balance;
    final state = session.state;
    final bank = content.banksById[_bankId] ?? content.banks.first;
    final term = _term ?? (b.loanTermsMonths.length > 1 ? b.loanTermsMonths[1] : b.loanTermsMonths.first);
    final score = state.finance.creditScore;
    final limit = BankMath.bankLoanLimit(state, content, bank);
    final minScoreFailed = score < bank.loanMinScore;
    final isStartup = state.finance.loans.isEmpty && LedgerMath.cash(state) == 0;

    final children = <Widget>[
      Row(
        children: [
          const Expanded(child: Text('Banka', style: AppText.label)),
          Text('Kredi notun: $score · ${BankMath.creditRatingLabel(score)}', style: AppText.small),
        ],
      ),
      const SizedBox(height: 8),
      for (final item in content.banks) ...[
        _BankOption(
          bank: item,
          selected: item.id == bank.id,
          rateLabel: '${formatRateBps(BankMath.loanRateBps(state, content, item))} yıllık',
          onTap: () => setState(() {
            _bankId = item.id;
            _amount = null;
          }),
        ),
        const SizedBox(height: 8),
      ],
      const SizedBox(height: 8),
    ];

    if (limit < b.loanMinKurus) {
      children.addAll([
        SoftCard(
          padding: const EdgeInsets.all(16),
          child: SoftEmptyState(
            icon: Icons.gavel_rounded,
            title: minScoreFailed ? 'Kredi notu yetersiz' : 'Kredi limiti yok',
            body: minScoreFailed
                ? '${bank.name} en az ${bank.loanMinScore} kredi notu ister. Şu anki notun: $score (${BankMath.creditRatingLabel(score)}).'
                : '${bank.name} için kullanılabilir limitin şu an yetersiz. Borçlarını azaltmak veya kârlılığını artırmak limitini yükseltir.',
          ),
        ),
        const SizedBox(height: 10),
        _PreviewBox(rows: [
          ('Kredi notu', '$score / 1900'),
          ('Asgari not şartı', '${bank.loanMinScore}'),
          ('Kullanılabilir limit', formatMoney(limit, whole: true)),
        ]),
        const SizedBox(height: 12),
        SoftButton(label: 'Kapat', variant: SoftButtonVariant.secondary, onPressed: () => Navigator.of(context).pop(), expand: true),
      ]);
    } else {
      final step = b.loanStepKurus;
      final int maxAmount = ((limit ~/ step) * step).toInt();
      // Yeni işletmeye kuruluş kredisi için raf dolduracak makul bir başlangıç tutarı önerilir.
      final int startupSuggested = step > 0 && maxAmount >= 10000000 ? 10000000 : maxAmount;
      final int baseDefault = isStartup ? startupSuggested : (b.loanMinKurus * 2);
      final int defaultAmount = maxAmount < baseDefault ? maxAmount : baseDefault;
      final int amount = (_amount ?? defaultAmount).clamp(b.loanMinKurus, maxAmount).toInt();
      final assessment = BankMath.assessLoan(state: state, content: content, bank: bank, amountKurus: amount, termMonths: term);
      final divisions = ((maxAmount - b.loanMinKurus) / step).round();
      final color = bankColor(bank.primaryColorHex);
      final relationship = state.banking.relationships[bank.id];

      children.addAll([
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
            activeTrackColor: color,
            inactiveTrackColor: AppColors.primarySoft,
            thumbColor: color,
            overlayColor: color.withValues(alpha: 0.12),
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
        const SizedBox(height: 14),
        if (!assessment.approved)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(color: AppColors.dangerSoft, borderRadius: BorderRadius.circular(18)),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.info_outline_rounded, color: AppColors.danger, size: 19),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    assessment.rejectionReason ?? 'Başvuru reddedildi.',
                    style: AppText.small.copyWith(color: AppColors.danger, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          )
        else
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Align(
              alignment: Alignment.centerLeft,
              child: SoftPill.success('Başvuru uygun görünüyor', icon: Icons.check_circle_outline_rounded, fontSize: 11),
            ),
          ),
        _PreviewBox(rows: [
          (bank.name, '${formatRateBps(assessment.annualRateBps)} yıllık faiz'),
          ('Aylık taksit', formatMoney(assessment.installmentKurus, whole: true)),
          ('Toplam geri ödeme', '≈ ${formatMoney(assessment.totalRepaymentKurus, whole: true)}'),
          ('Toplam faiz', '≈ ${formatMoney(assessment.totalRepaymentKurus - amount, whole: true)}'),
        ]),
        const SizedBox(height: 8),
        Text(
          'Risk primi: +${formatRateBps(assessment.riskPremiumBps)} · İlişki indirimi: −${formatRateBps(assessment.relationshipDiscountBps)} · '
          'İlişki seviyesi: ${BankMath.relationshipLevel(relationship)}/5',
          style: AppText.small,
        ),
        const SizedBox(height: 14),
        SoftButton(
          label: assessment.approved ? 'Krediyi Kullan' : 'Başvuru Reddedildi',
          icon: Icons.account_balance_wallet_outlined,
          busy: _busy,
          onPressed: _busy || !assessment.approved ? null : () => _submit(bank, amount, term),
          expand: true,
        ),
        const SizedBox(height: 6),
        const Text(
          'Kredi tutarı seçilen bankanın vadesiz hesabına yatırılır. Son taksit yuvarlama nedeniyle birkaç kuruş farklı olabilir.',
          style: AppText.small,
          textAlign: TextAlign.center,
        ),
      ]);
    }

    return SoftSheetBody(
      title: isStartup ? 'Kuruluş Kredisi' : 'Kredi Başvurusu',
      subtitle: isStartup
          ? 'Sıfır sermayeyle başlıyorsun. Bankanın kuruluş kredisi limiti ve kredi notun değerlendirilir.'
          : 'Banka; kredi notunu, borçluluğunu ve nakit akışını değerlendirir.',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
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
  const _DepositSheet({this.bankId});
  final String? bankId;

  @override
  ConsumerState<_DepositSheet> createState() => _DepositSheetState();
}

class _DepositSheetState extends ConsumerState<_DepositSheet> {
  String? _bankId;
  int? _term;
  int? _amount;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _bankId = widget.bankId ?? ref.read(gameContentProvider).valueOrNull?.banks.first.id;
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final content = session.content;
    final b = content.balance;
    final state = session.state;
    final cash = LedgerMath.cash(state);
    final bank = content.banksById[_bankId] ?? content.banks.first;
    final term = _term ?? (b.depositTermsDays.contains(30) ? 30 : b.depositTermsDays.first);

    if (cash < b.depositMinKurus) {
      return SoftSheetBody(
        title: 'Vadeli Mevduat Aç',
        subtitle: 'Vadeli mevduat için yeterli likit nakit yok.',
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
            ValueRow(label: 'Kullanılabilir likit', value: formatMoney(cash, whole: true), bold: true),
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
    final rateBps = BankMath.depositRateBps(state, content, bank, term);
    final interest = LedgerMath.depositInterest(amount, rateBps, term);
    final daily = LedgerMath.depositDailyInterest(amount, rateBps);
    final divisions = ((maxAmount - b.depositMinKurus) / step).round();
    final color = bankColor(bank.primaryColorHex);

    return SoftSheetBody(
      title: 'Vadeli Mevduat Aç',
      subtitle: 'Vade sonunda anapara ve faiz seçilen bankanın vadesiz hesabına döner.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Banka', style: AppText.label),
          const SizedBox(height: 8),
          for (final item in content.banks) ...[
            _BankOption(
              bank: item,
              selected: item.id == bank.id,
              rateLabel: '${formatRateBps(BankMath.depositRateBps(state, content, item, term))} yıllık',
              onTap: () => setState(() => _bankId = item.id),
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 8),
          const Text('Vade', style: AppText.label),
          const SizedBox(height: 8),
          SegmentedPills(
            labels: [for (final t in b.depositTermsDays) '$t gün'],
            selectedIndex: b.depositTermsDays.indexOf(term),
            onChanged: (i) => setState(() => _term = b.depositTermsDays[i]),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const Expanded(child: Text('Mevduat tutarı', style: AppText.label)),
              Text('Likit ${formatMoney(maxAmount, whole: true)}', style: AppText.small),
            ],
          ),
          const SizedBox(height: 4),
          Text(formatMoney(amount, whole: true), style: AppText.numberHero),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: color,
              inactiveTrackColor: AppColors.primarySoft,
              thumbColor: color,
              overlayColor: color.withValues(alpha: 0.12),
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
          const SizedBox(height: 10),
          _PreviewBox(rows: [
            ('${bank.name} · $term gün', '${formatRateBps(rateBps)} yıllık faiz'),
            ('Günlük faiz tahmini', formatMoney(daily, whole: true)),
            ('Vade sonu faiz', '+${formatMoney(interest, whole: true)}'),
            ('Vade sonu toplam', formatMoney(amount + interest, whole: true)),
          ]),
          const SizedBox(height: 16),
          SoftButton(
            label: 'Mevduatı Aç',
            icon: Icons.savings_outlined,
            busy: _busy,
            onPressed: _busy ? null : () => _submit(bank, amount, term),
            expand: true,
          ),
          const SizedBox(height: 6),
          const Text(
            'Vadeler 7, 30, 90, 180 ve 365 gündür. Erken bozulursa tahakkuk etmiş faiz kaybedilir. İlk açılışta vadesiz hesap otomatik açılır.',
            style: AppText.small,
            textAlign: TextAlign.center,
          ),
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
    required this.onTap,
  });

  final BankDef bank;
  final bool selected;
  final String rateLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final primary = bankColor(bank.primaryColorHex);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? primary.withValues(alpha: 0.09) : AppColors.surfaceMuted,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? primary : Colors.transparent, width: 1.4),
        ),
        child: Row(
          children: [
            BankLogo(bank: bank, size: 34),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(bank.name, style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 1),
                  Text(bank.description, style: AppText.small, maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            const SizedBox(width: 6),
            SoftPill(
              rateLabel,
              background: selected ? AppColors.surface : AppColors.primarySoft,
              fontSize: 10.5,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            ),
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
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
