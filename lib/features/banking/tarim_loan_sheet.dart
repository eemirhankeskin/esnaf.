import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/providers.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../shared/soft_widgets.dart';
import 'loan_flow_utils.dart';

const _tarimRed = Color(0xFFD64545);
const _tarimCream = Color(0xFFF3F5EA);
const _tarimInk = Color(0xFF1F2A21);
const _tarimMuted = Color(0xFF6E7B6E);
const _tarimSoftRed = Color(0xFFFBE5E7);

/// Tarım Bankası'na özgü kredi başvurusu: kırmızı-krem, çiftçi/esnaf odaklı
/// klasik form. Yalnızca Tarım Bankası'nın şartlarını gösterir.
class TarimLoanSheet extends ConsumerStatefulWidget {
  const TarimLoanSheet({super.key, required this.bankId});

  final String bankId;

  @override
  ConsumerState<TarimLoanSheet> createState() => _TarimLoanSheetState();
}

class _TarimLoanSheetState extends ConsumerState<TarimLoanSheet> {
  int? _term;
  int? _amount;
  bool _busy = false;

  Future<void> _submit(LoanQuote q) async {
    setState(() => _busy = true);
    final result = await ref.read(gameSessionProvider.notifier).takeLoan(q.bank.id, q.amount, q.term);
    if (!mounted) return;
    setState(() => _busy = false);
    if (result.ok) {
      showAppSnack(context, result.message);
      Navigator.of(context).pop();
    } else {
      await showMessageDialog(context, title: 'Kredi kullanılamadı', body: result.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final b = session.content.balance;
    final q = quoteBankLoan(session: session, bankId: widget.bankId, selectedTerm: _term, selectedAmount: _amount);
    final score = session.state.finance.creditScore;
    final large = q.bank.largeLoanThresholdKurus > 0
        ? '${formatMoney(q.bank.largeLoanThresholdKurus, whole: true)} · not ≥ ${q.bank.largeLoanMinScore}'
        : 'Yok';

    return SoftSheetBody(
      title: q.isStartup ? 'Kuruluş Kredisi' : 'Tarım Kredi Başvurusu',
      subtitle: '${q.bank.name} · Geleneksel esnaf ve üretici finansmanı',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(color: _tarimCream, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFDDE5D2))),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: _tarimRed, borderRadius: BorderRadius.circular(99)),
                      child: const Text('TARIM', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 0.6)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        q.bank.name,
                        key: const Key('loan_terms_bank_name'),
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: _tarimInk),
                      ),
                    ),
                    Text('Notun: $score / 1900', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: _tarimMuted)),
                  ],
                ),
                const SizedBox(height: 8),
                _TermRow(label: 'Asgari kredi notu', value: '${q.bank.loanMinScore}'),
                _TermRow(label: 'Büyük kredi eşiği', value: large),
                _TermRow(label: 'İlişki indirimi', value: 'seviye başına ${q.bank.relationshipRateDiscountBps} baz puan'),
                _TermRow(label: 'Kullanılabilir limit', value: formatMoney(q.limit, whole: true), last: true),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (!q.canApply) ...[
            SoftCard(
              padding: const EdgeInsets.all(14),
              child: SoftEmptyState(
                icon: Icons.gavel_rounded,
                title: q.minScoreFailed ? 'Kredi notu yetersiz' : 'Kredi limiti yok',
                body: q.minScoreFailed
                    ? '${q.bank.name} en az ${q.bank.loanMinScore} kredi notu ister. Şu anki notun: $score.'
                    : '${q.bank.name} için kullanılabilir limitin şu an yetersiz.',
              ),
            ),
            const SizedBox(height: 10),
            SoftButton(label: 'Kapat', variant: SoftButtonVariant.secondary, onPressed: () => Navigator.of(context).pop(), expand: true),
          ] else ...[
            Row(
              children: [
                const Expanded(child: Text('Kredi tutarı', style: AppText.label)),
                Text('Limit ${formatMoney(q.maxAmount, whole: true)}', style: AppText.small),
              ],
            ),
            const SizedBox(height: 4),
            Text(formatMoney(q.amount, whole: true), style: AppText.numberHero.copyWith(color: _tarimInk)),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: _tarimRed,
                inactiveTrackColor: _tarimSoftRed,
                thumbColor: _tarimRed,
                overlayColor: _tarimRed.withValues(alpha: 0.12),
                trackHeight: 6,
              ),
              child: Slider(
                value: q.amount.toDouble(),
                min: b.loanMinKurus.toDouble(),
                max: q.maxAmount.toDouble(),
                divisions: q.divisions == 0 ? null : q.divisions,
                onChanged: q.divisions == 0
                    ? null
                    : (v) => setState(() => _amount = ((v / q.step).round() * q.step).clamp(b.loanMinKurus, q.maxAmount).toInt()),
              ),
            ),
            const Text('Vade', style: AppText.label),
            const SizedBox(height: 8),
            SegmentedPills(
              labels: [for (final t in b.loanTermsMonths) '$t ay'],
              selectedIndex: b.loanTermsMonths.indexOf(q.term),
              onChanged: (i) => setState(() => _term = b.loanTermsMonths[i]),
            ),
            const SizedBox(height: 14),
            if (!q.approved)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(color: AppColors.dangerSoft, borderRadius: BorderRadius.circular(14)),
                child: Text(q.rejectionMessage, style: AppText.small.copyWith(color: AppColors.danger, fontWeight: FontWeight.w600)),
              ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(color: _tarimCream, borderRadius: BorderRadius.circular(14)),
              child: Column(
                children: [
                  _TermRow(label: 'Yıllık faiz', value: formatRateBps(q.assessment!.annualRateBps)),
                  _TermRow(label: 'Aylık taksit', value: formatMoney(q.assessment!.installmentKurus, whole: true)),
                  _TermRow(label: 'Toplam geri ödeme', value: formatMoney(q.assessment!.totalRepaymentKurus, whole: true)),
                  _TermRow(label: 'Toplam faiz', value: formatMoney(q.assessment!.totalRepaymentKurus - q.amount, whole: true), last: true),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Risk primi +${formatRateBps(q.assessment!.riskPremiumBps)} · İlişki indirimi −${formatRateBps(q.assessment!.relationshipDiscountBps)}',
              style: AppText.small.copyWith(color: _tarimMuted),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 50,
              child: FilledButton.icon(
                key: const Key('loan_submit_button'),
                onPressed: _busy || !q.approved ? null : () => _submit(q),
                icon: const Icon(Icons.request_quote_outlined, size: 18),
                label: Text(_busy ? 'Gönderiliyor…' : (q.approved ? 'Krediyi Kullan' : 'Başvuru Reddedildi')),
                style: FilledButton.styleFrom(
                  backgroundColor: _tarimRed,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: const Color(0xFFE3C1C4),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Kredi tutarı Tarım Bankası vadesiz hesabına yatırılır.',
              style: TextStyle(fontSize: 11, color: _tarimMuted),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }
}

class _TermRow extends StatelessWidget {
  const _TermRow({required this.label, required this.value, this.last = false});
  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: 6, bottom: last ? 6 : 0),
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 11.5, color: _tarimMuted))),
          Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _tarimInk)),
        ],
      ),
    );
  }
}
