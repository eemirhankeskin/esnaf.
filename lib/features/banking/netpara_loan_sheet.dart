import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/providers.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../shared/soft_widgets.dart';
import 'loan_flow_utils.dart';

const _netBlue = Color(0xFF146EF5);
const _netCyan = Color(0xFF12B8C4);
const _netInk = Color(0xFF12213A);
const _netMuted = Color(0xFF62718A);
const _netSoft = Color(0xFFEAF2FF);

/// NetPara'ya özgü dijital kredi başvurusu: hızlı tutar çipleri, mavi-turkuaz
/// kart ve yalnızca NetPara şartları.
class NetParaLoanSheet extends ConsumerStatefulWidget {
  const NetParaLoanSheet({super.key, required this.bankId});

  final String bankId;

  @override
  ConsumerState<NetParaLoanSheet> createState() => _NetParaLoanSheetState();
}

class _NetParaLoanSheetState extends ConsumerState<NetParaLoanSheet> {
  int? _term;
  int? _amount;
  bool _busy = false;

  static const _quickAmounts = <int>[1000000, 2500000, 5000000, 10000000];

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
    final chips = _quickAmounts.where((a) => a >= b.loanMinKurus && a <= q.maxAmount).toList();

    return SoftSheetBody(
      title: q.isStartup ? 'NetPara Kuruluş Kredisi' : 'NetPara Hızlı Kredi',
      subtitle: 'NetPara · Dijital başvuru, anında değerlendirme',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [_netBlue, _netCyan]),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.bolt_rounded, color: Colors.white, size: 20),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        q.bank.name,
                        key: const Key('loan_terms_bank_name'),
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.22), borderRadius: BorderRadius.circular(99)),
                      child: Text('Not $score', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Colors.white)),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text('Dijital limitin', style: TextStyle(fontSize: 11, color: Colors.white70, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(formatMoney(q.limit, whole: true), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: Colors.white, height: 1.05)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            decoration: BoxDecoration(color: _netSoft, borderRadius: BorderRadius.circular(14)),
            child: Column(
              children: [
                _NetTermRow(label: 'Asgari kredi notu', value: '${q.bank.loanMinScore}'),
                _NetTermRow(label: 'Büyük kredi eşiği', value: large),
                _NetTermRow(label: 'İlişki indirimi', value: 'seviye başına ${q.bank.relationshipRateDiscountBps} baz puan'),
                _NetTermRow(label: 'Limit çarpanı', value: '${(q.bank.loanLimitMultiplierBps / 100).toStringAsFixed(2).replaceAll('.', ',')}×', last: true),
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
            if (chips.isNotEmpty) ...[
              const Text('Hızlı tutar', style: AppText.label),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final a in chips)
                    GestureDetector(
                      key: Key('loan_quick_$a'),
                      onTap: () => setState(() => _amount = a),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                        decoration: BoxDecoration(
                          color: q.amount == a ? _netBlue : Colors.white,
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(color: q.amount == a ? _netBlue : const Color(0xFFD6E2F5)),
                        ),
                        child: Text(
                          formatMoney(a, whole: true),
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: q.amount == a ? Colors.white : _netInk),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            Row(
              children: [
                const Expanded(child: Text('Kredi tutarı', style: AppText.label)),
                Text('${formatMoney(q.amount, whole: true)} / ${formatMoney(q.maxAmount, whole: true)}', style: AppText.small),
              ],
            ),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: _netBlue,
                inactiveTrackColor: _netSoft,
                thumbColor: _netBlue,
                overlayColor: _netBlue.withValues(alpha: 0.12),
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
              )
            else
              const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: SoftPill.success('Dijital ön onay hazır', icon: Icons.verified_rounded, fontSize: 11),
                ),
              ),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
              decoration: BoxDecoration(color: _netSoft, borderRadius: BorderRadius.circular(16)),
              child: Column(
                children: [
                  _NetTermRow(label: 'Yıllık faiz', value: formatRateBps(q.assessment!.annualRateBps)),
                  _NetTermRow(label: 'Aylık taksit', value: formatMoney(q.assessment!.installmentKurus, whole: true)),
                  _NetTermRow(label: 'Toplam geri ödeme', value: formatMoney(q.assessment!.totalRepaymentKurus, whole: true)),
                  _NetTermRow(label: 'Toplam faiz', value: formatMoney(q.assessment!.totalRepaymentKurus - q.amount, whole: true), last: true),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Risk primi +${formatRateBps(q.assessment!.riskPremiumBps)} · İlişki indirimi −${formatRateBps(q.assessment!.relationshipDiscountBps)} · ${formatMoney(q.assessment!.installmentKurus, whole: true)} × ${q.term} ay',
              style: AppText.small.copyWith(color: _netMuted),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 50,
              child: FilledButton.icon(
                key: const Key('loan_submit_button'),
                onPressed: _busy || !q.approved ? null : () => _submit(q),
                icon: const Icon(Icons.bolt_rounded, size: 19),
                label: Text(_busy ? 'Gönderiliyor…' : (q.approved ? 'Krediyi Kullan' : 'Başvuru Reddedildi')),
                style: FilledButton.styleFrom(
                  backgroundColor: _netBlue,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: const Color(0xFFB8C9E4),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Kredi tutarı NetPara vadesiz hesabına anında yatırılır.',
              style: TextStyle(fontSize: 11, color: _netMuted),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }
}

class _NetTermRow extends StatelessWidget {
  const _NetTermRow({required this.label, required this.value, this.last = false});
  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: 5, bottom: last ? 5 : 0),
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 11.5, color: _netMuted))),
          Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _netInk)),
        ],
      ),
    );
  }
}
