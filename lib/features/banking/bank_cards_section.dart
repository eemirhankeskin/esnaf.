import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/providers.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/entities/payment_cards.dart';
import '../shared/soft_widgets.dart';

Future<void> _copyToClipboard(BuildContext context, String text, String message) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (!context.mounted) return;
  showAppSnack(context, message);
}

String _cardInfoText(PaymentCard card, String bankName) {
  return '${card.typeLabel} (${card.network})\n'
      'Banka: $bankName\n'
      'Kart Sahibi: ${card.holderName}\n'
      'Kart No: ${card.formattedNumber}\n'
      'Son Kullanma: ${card.expiryLabel}\n'
      'CVV: ${card.cvv}';
}

/// Banka uygulamalarının ortak Kartlarım bölümü: banka kartı ve kredi kartı
/// başvurusu, kart bilgileri, dondurma/iptal ve kredi kartı borç ödeme.
class BankCardsSection extends ConsumerWidget {
  const BankCardsSection({
    super.key,
    required this.bankId,
    required this.primary,
    required this.accent,
  });

  final String bankId;
  final Color primary;
  final Color accent;

  Future<void> _run(BuildContext context, WidgetRef ref, Future<dynamic> Function() action) async {
    final result = await action();
    if (!context.mounted) return;
    final ok = result.ok as bool;
    final message = result.message as String;
    if (message.isNotEmpty) showAppSnack(context, message, error: !ok);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final state = session.state;
    final bank = session.content.banksById[bankId];
    if (bank == null) return const SizedBox.shrink();
    final hasAccount = state.banking.hasAccount(bankId);
    final cards = state.banking.cardsOfBank(bankId).where((c) => c.status != 'cancelled').toList();
    final hasDebit = cards.any((c) => c.isDebit);
    final hasCredit = cards.any((c) => c.isCredit);
    final controller = ref.read(gameSessionProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [primary, Color.lerp(primary, accent, 0.55)!]),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              const Icon(Icons.credit_card_rounded, color: Colors.white, size: 28),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Kartlarım', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white)),
                    Text(
                      hasAccount ? 'Banka kartı ve kredi kartı bu bankaya özeldir.' : 'Kart başvurusu için önce vadesiz hesap aç.',
                      style: const TextStyle(fontSize: 10.5, color: Colors.white70, height: 1.3),
                    ),
                  ],
                ),
              ),
              Text('${cards.length} kart', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Colors.white)),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (!hasAccount)
          Container(
            key: Key('cards_need_account_$bankId'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(color: AppColors.warningSoft, borderRadius: BorderRadius.circular(12)),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, size: 18, color: AppColors.warning),
                SizedBox(width: 7),
                Expanded(
                  child: Text(
                    'Kart alabilmek için önce bu bankada vadesiz hesap açmalısın. Hesap sekmesindeki “Vadesiz Hesap Aç” düğmesini kullan.',
                    style: TextStyle(fontSize: 11, color: AppColors.warning, fontWeight: FontWeight.w700, height: 1.35),
                  ),
                ),
              ],
            ),
          ),
        Row(
          children: [
            Expanded(
              child: _ApplyCardButton(
                key: Key('card_apply_debit_$bankId'),
                icon: Icons.credit_card_rounded,
                title: 'Banka Kartı',
                subtitle: hasDebit ? 'Aktif kartın var' : 'Vadesiz hesaba bağlı',
                color: primary,
                enabled: hasAccount && !hasDebit,
                onTap: () => _run(context, ref, () => controller.applyDebitCard(bankId)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _ApplyCardButton(
                key: Key('card_apply_credit_$bankId'),
                icon: Icons.credit_score_rounded,
                title: 'Kredi Kartı',
                subtitle: hasCredit ? 'Aktif kartın var' : 'Limitli, ekstreli',
                color: accent,
                enabled: hasAccount && !hasCredit,
                onTap: () => _run(context, ref, () => controller.applyCreditCard(bankId)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (cards.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
            child: const Text('Bu bankada henüz kartın yok. Yukarıdaki başvuru düğmeleriyle kart oluşturabilirsin.', style: AppText.small, textAlign: TextAlign.center),
          )
        else
          for (final card in cards) ...[
            _CardVisual(card: card, bankName: bank.name, primary: primary, accent: accent),
            const SizedBox(height: 8),
            _CardActions(
              card: card,
              onFreeze: card.status == 'cancelled'
                  ? null
                  : () => _run(context, ref, () => controller.toggleCardFreeze(card.id)),
              onCancel: card.status == 'cancelled' ? null : () async {
                final ok = await showConfirmDialog(
                  context,
                  title: 'Kart iptal edilsin mi?',
                  body: '${card.typeLabel} **** ${card.last4} kalıcı olarak iptal edilecek.',
                  confirmLabel: 'İptal Et',
                  danger: true,
                );
                if (!ok || !context.mounted) return;
                await _run(context, ref, () => controller.cancelCard(card.id));
              },
              onPayMin: card.isCredit && card.minPaymentKurus > 0
                  ? () => _run(context, ref, () => controller.payCreditCard(card.id, card.minPaymentKurus))
                  : null,
              onPayFull: card.isCredit && card.debtKurus > 0
                  ? () => _run(context, ref, () => controller.payCreditCard(card.id, card.debtKurus))
                  : null,
              onCopyInfo: () => _copyToClipboard(context, _cardInfoText(card, bank.name), 'Kart bilgileri kopyalandı.'),
            ),
            const SizedBox(height: 12),
          ],
      ],
    );
  }
}

class _ApplyCardButton extends StatelessWidget {
  const _ApplyCardButton({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: enabled ? Colors.white : Colors.white.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: enabled ? 0.35 : 0.12)),
        ),
        child: Row(
          children: [
            Icon(icon, color: enabled ? color : AppColors.textMuted, size: 22),
            const SizedBox(width: 7),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: enabled ? AppColors.text : AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text(subtitle, style: const TextStyle(fontSize: 9.5, color: AppColors.textSecondary), maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CardVisual extends StatelessWidget {
  const _CardVisual({required this.card, required this.bankName, required this.primary, required this.accent});
  final PaymentCard card;
  final String bankName;
  final Color primary;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final frozen = card.status == 'frozen';
    final base = card.isCredit ? Color.lerp(primary, Colors.black, 0.25)! : primary;
    final second = card.isCredit ? accent : Color.lerp(primary, accent, 0.55)!;
    return Container(
      key: Key('card_item_${card.id}'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [base, second]),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [BoxShadow(color: base.withValues(alpha: 0.25), blurRadius: 14, offset: const Offset(0, 7))],
      ),
      child: Opacity(
        opacity: frozen ? 0.62 : 1,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(bankName, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                const SizedBox(width: 6),
                if (frozen) const Padding(padding: EdgeInsets.only(right: 5), child: Icon(Icons.ac_unit_rounded, size: 15, color: Colors.white)),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(99)),
                  child: Text(card.typeLabel, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Colors.white)),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(card.formattedNumber, key: Key('card_number_${card.id}'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Colors.white, letterSpacing: 1.1)),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  key: Key('card_copy_number_${card.id}'),
                  tooltip: 'Kart numarasını kopyala',
                  onPressed: () => _copyToClipboard(context, card.formattedNumber, 'Kart numarası kopyalandı.'),
                  icon: const Icon(Icons.copy_rounded, size: 15, color: Colors.white70),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(width: 28, height: 28),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: _CardMeta(label: 'KART SAHİBİ', value: card.holderName)),
                const SizedBox(width: 8),
                Expanded(child: _CardMeta(label: 'SON KULLANMA', value: card.expiryLabel)),
                const SizedBox(width: 8),
                _CardMeta(label: 'CVV', value: card.cvv),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(card.network, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Colors.white70, letterSpacing: 0.4)),
                const Spacer(),
                Text(frozen ? 'Dondurulmuş' : 'Aktif', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white)),
              ],
            ),
            if (card.isCredit) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(10)),
                child: Row(
                  children: [
                    Expanded(child: _CardMeta(label: 'LİMİT', value: formatMoney(card.creditLimitKurus, whole: true))),
                    Expanded(child: _CardMeta(label: 'KULLANILABİLİR', value: formatMoney(card.availableLimitKurus, whole: true))),
                    Expanded(child: _CardMeta(label: 'BORÇ', value: formatMoney(card.debtKurus, whole: true))),
                  ],
                ),
              ),
              if (card.statementDebtKurus > 0) ...[
                const SizedBox(height: 6),
                Text(
                  'Ekstre borcu: ${formatMoney(card.statementDebtKurus, whole: true)} · Asgari: ${formatMoney(card.minPaymentKurus, whole: true)}'
                  '${card.statementDueDay > 0 ? ' · Son ödeme günü: ${card.statementDueDay}' : ''}',
                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _CardMeta extends StatelessWidget {
  const _CardMeta({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 8, fontWeight: FontWeight.w700, color: Colors.white60, letterSpacing: 0.4)),
        Text(value, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis),
      ],
    );
  }
}

class _CardActions extends StatelessWidget {
  const _CardActions({
    required this.card,
    required this.onFreeze,
    required this.onCancel,
    required this.onPayMin,
    required this.onPayFull,
    required this.onCopyInfo,
  });
  final PaymentCard card;
  final VoidCallback? onFreeze;
  final VoidCallback? onCancel;
  final VoidCallback? onPayMin;
  final VoidCallback? onPayFull;
  final VoidCallback onCopyInfo;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SoftButton(
          key: Key('card_copy_${card.id}'),
          label: 'Kart Bilgilerini Kopyala',
          icon: Icons.copy_all_rounded,
          dense: true,
          variant: SoftButtonVariant.secondary,
          onPressed: onCopyInfo,
        ),
        const SizedBox(height: 6),
        if (card.isCredit && card.debtKurus > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                if (onPayMin != null)
                  Expanded(
                    child: SoftButton(
                      key: Key('card_pay_min_${card.id}'),
                      label: 'Asgari Öde',
                      icon: Icons.payments_outlined,
                      dense: true,
                      variant: SoftButtonVariant.secondary,
                      onPressed: onPayMin,
                    ),
                  ),
                if (onPayMin != null && onPayFull != null) const SizedBox(width: 6),
                if (onPayFull != null)
                  Expanded(
                    child: SoftButton(
                      key: Key('card_pay_full_${card.id}'),
                      label: 'Tamamını Öde',
                      icon: Icons.done_all_rounded,
                      dense: true,
                      onPressed: onPayFull,
                    ),
                  ),
              ],
            ),
          ),
        Row(
          children: [
            Expanded(
              child: SoftButton(
                key: Key('card_freeze_${card.id}'),
                label: card.status == 'frozen' ? 'Kartı Aç' : 'Dondur',
                dense: true,
                variant: SoftButtonVariant.secondary,
                onPressed: onFreeze,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: SoftButton(
                key: Key('card_cancel_${card.id}'),
                label: 'İptal Et',
                dense: true,
                variant: SoftButtonVariant.danger,
                onPressed: onCancel,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
