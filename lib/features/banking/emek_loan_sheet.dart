import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/providers.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/finance/ledger.dart';
import '../shared/soft_widgets.dart';
import 'loan_flow_utils.dart';

const _emekMaroon = Color(0xFF7A1F2B);
const _emekSilver = Color(0xFF9CA3AF);
const _emekInk = Color(0xFF24181A);
const _emekMuted = Color(0xFF7D6B6E);
const _emekSoft = Color(0xFFF7E9EB);

/// Emek Bankası'na özgü klasik/kurumsal kredi başvurusu: vade kartları ve
/// bordo-gümüş kurumsal görünüm. Yalnızca Emek Bankası şartlarını gösterir.
class EmekLoanSheet extends ConsumerStatefulWidget {
  const EmekLoanSheet({super.key, required this.bankId});

  final String bankId;

  @override
  ConsumerState<EmekLoanSheet> createState() => _EmekLoanSheetState();
}

class _EmekLoanSheetState extends ConsumerState<EmekLoanSheet> {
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
        : 'Yok (esnek değerlendirme)';
    final rate = q.assessment?.annualRateBps ?? 0;

    return SoftSheetBody(
      title: q.isStartup ? 'Emek Kuruluş Kredisi' : 'Emek Kredi Başvurusu',
      subtitle: 'Emek Bankası · Klasik ve kurumsal kredi çözümü',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            decoration: BoxDecoration(
              color: _emekMaroon,
              borderRadius: BorderRadius.circular(16),
              boxShadow: const [BoxShadow(color: Color(0x337A1F2B), blurRadius: 14, offset: Offset(0, 6))],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(9), border: Border.all(color: _emekSilver, width: 1.2)),
                      child: const Icon(Icons.account_balance_rounded, size: 15, color: _emekSilver),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        q.bank.name,
                        key: const Key('loan_terms_bank_name'),
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white),
                      ),
                    ),
                    Text('Not $score / 1900', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFFE3C7CC))),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Kullanılabilir limit', style: TextStyle(fontSize: 10.5, color: Color(0xFFE3C7CC), fontWeight: FontWeight.w600)),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(formatMoney(q.limit, whole: true), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white, height: 1.05)),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(8)),
                      child: const Text('KURUMSAL', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: _emekSilver, letterSpacing: 0.7)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            decoration: BoxDecoration(color: _emekSoft, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFEAD4D7))),
            child: Column(
              children: [
                _EmekTermRow(label: 'Asgari kredi notu', value: '${q.bank.loanMinScore}'),
                _EmekTermRow(label: 'Büyük kredi eşiği', value: large),
                _EmekTermRow(label: 'İlişki indirimi', value: 'seviye başına ${q.bank.relationshipRateDiscountBps} baz puan', last: true),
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
            Text(formatMoney(q.amount, whole: true), style: AppText.numberHero.copyWith(color: _emekInk)),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: _emekMaroon,
                inactiveTrackColor: _emekSoft,
                thumbColor: _emekMaroon,
                overlayColor: _emekMaroon.withValues(alpha: 0.12),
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
            const Text('Vade planı', style: AppText.label),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final t in b.loanTermsMonths) ...[
                  if (t != b.loanTermsMonths.first) const SizedBox(width: 6),
                  Expanded(
                    child: GestureDetector(
                      key: Key('emek_term_$t'),
                      onTap: () => setState(() => _term = t),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                        decoration: BoxDecoration(
                          color: q.term == t ? _emekMaroon : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: q.term == t ? _emekMaroon : const Color(0xFFE3D3D5)),
                        ),
                        child: Column(
                          children: [
                            Text('$t ay', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: q.term == t ? Colors.white : _emekInk)),
                            const SizedBox(height: 2),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                formatMoney(LedgerMath.monthlyInstallment(q.amount, rate, t), whole: true),
                                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: q.term == t ? const Color(0xFFF0DADD) : _emekMuted),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            if (!q.approved)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(color: AppColors.dangerSoft, borderRadius: BorderRadius.circular(14)),
                child: Text(q.rejectionMessage, style: AppText.small.copyWith(color: AppColors.danger, fontWeight: FontWeight.w600)),
              ),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
              decoration: BoxDecoration(color: _emekSoft, borderRadius: BorderRadius.circular(14)),
              child: Column(
                children: [
                  _EmekTermRow(label: 'Yıllık faiz', value: formatRateBps(q.assessment!.annualRateBps)),
                  _EmekTermRow(label: 'Aylık taksit', value: formatMoney(q.assessment!.installmentKurus, whole: true)),
                  _EmekTermRow(label: 'Toplam geri ödeme', value: formatMoney(q.assessment!.totalRepaymentKurus, whole: true)),
                  _EmekTermRow(label: 'Toplam faiz', value: formatMoney(q.assessment!.totalRepaymentKurus - q.amount, whole: true), last: true),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Risk primi +${formatRateBps(q.assessment!.riskPremiumBps)} · İlişki indirimi −${formatRateBps(q.assessment!.relationshipDiscountBps)} · Emek avantajı: esnek not değerlendirmesi',
              style: AppText.small.copyWith(color: _emekMuted),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 50,
              child: FilledButton.icon(
                key: const Key('loan_submit_button'),
                onPressed: _busy || !q.approved ? null : () => _submit(q),
                icon: const Icon(Icons.account_balance_rounded, size: 18),
                label: Text(_busy ? 'Gönderiliyor…' : (q.approved ? 'Krediyi Kullan' : 'Başvuru Reddedildi')),
                style: FilledButton.styleFrom(
                  backgroundColor: _emekMaroon,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: const Color(0xFFD3B9BD),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Kredi tutarı Emek Bankası vadesiz hesabına yatırılır.',
              style: TextStyle(fontSize: 11, color: _emekMuted),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }
}

class _EmekTermRow extends StatelessWidget {
  const _EmekTermRow({required this.label, required this.value, this.last = false});
  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: 5, bottom: last ? 5 : 0),
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 11.5, color: _emekMuted))),
          Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _emekInk)),
        ],
      ),
    );
  }
}
