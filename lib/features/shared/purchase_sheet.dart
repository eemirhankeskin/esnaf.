import 'package:flutter/material.dart';

import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/content/content_models.dart';
import '../../domain/entities/finance.dart';
import '../../domain/entities/game_state.dart';
import '../../domain/entities/payment_cards.dart';
import 'soft_widgets.dart';

/// Satın alma sonucu: [cardId] null ise nakit, doluysa seçilen kart.
class PurchaseChoice {
  const PurchaseChoice({this.cardId});
  final String? cardId;
}

/// Tekrarlanabilir satın alma alt kartı: nakit veya aktif banka/kredi kartları
/// arasından ödeme yöntemi seçtirir. Gelecekteki tüm satın alma akışlarında
/// kullanılmak üzere [amountKurus] ve açıklama dışarıdan verilir.
Future<PurchaseChoice?> showPurchaseSheet({
  required BuildContext context,
  required String title,
  required String subtitle,
  required int amountKurus,
  required GameState state,
  required GameContent content,
}) {
  return showSoftSheet<PurchaseChoice>(
    context: context,
    builder: (_) => _PurchaseSheetContent(
      title: title,
      subtitle: subtitle,
      amountKurus: amountKurus,
      state: state,
      content: content,
    ),
  );
}

class _PurchaseSheetContent extends StatelessWidget {
  const _PurchaseSheetContent({
    required this.title,
    required this.subtitle,
    required this.amountKurus,
    required this.state,
    required this.content,
  });

  final String title;
  final String subtitle;
  final int amountKurus;
  final GameState state;
  final GameContent content;

  @override
  Widget build(BuildContext context) {
    final cash = state.finance.balance(Accounts.cash);
    final cards = state.banking.cards.where((c) => c.isActive).toList();
    return SoftSheetBody(
      key: const Key('purchase_sheet'),
      title: title,
      subtitle: subtitle,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(14)),
              child: Row(
                children: [
                  const Icon(Icons.receipt_long_rounded, size: 18, color: AppColors.primary),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text('Ödenecek tutar', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primary)),
                  ),
                  Text(
                    formatMoney(amountKurus, whole: true),
                    key: const Key('purchase_amount'),
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.primary),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Text('Ödeme yöntemi', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.text)),
            const SizedBox(height: 8),
            _OptionRow(
              key: const Key('purchase_option_cash'),
              icon: Icons.payments_rounded,
              title: 'Nakit',
              subtitle: 'Kasadan ödenir · Kullanılabilir: ${formatMoney(cash, whole: true)}',
              enabled: cash >= amountKurus,
              disabledNote: 'Yetersiz bakiye',
              onTap: () => Navigator.of(context).pop(const PurchaseChoice()),
            ),
            for (final card in cards) ...[
              const SizedBox(height: 8),
              _CardOption(
                key: Key('purchase_option_card_${card.id}'),
                card: card,
                bankName: content.bankName(card.bankId),
                amountKurus: amountKurus,
                state: state,
                onTap: () => Navigator.of(context).pop(PurchaseChoice(cardId: card.id)),
              ),
            ],
            if (cards.isEmpty) ...[
              const SizedBox(height: 10),
              const Text(
                'Kartla ödemek için banka uygulamasından banka veya kredi kartı alabilirsin.',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textMuted, height: 1.35),
              ),
            ],
            const SizedBox(height: 10),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Vazgeç', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ],
        ),
      ),
    );
  }
}

class _CardOption extends StatelessWidget {
  const _CardOption({
    super.key,
    required this.card,
    required this.bankName,
    required this.amountKurus,
    required this.state,
    required this.onTap,
  });

  final PaymentCard card;
  final String bankName;
  final int amountKurus;
  final GameState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final usable = card.isDebit ? state.banking.demandOf(card.bankId) : card.availableLimitKurus;
    final enabled = usable >= amountKurus;
    final availableLabel = card.isDebit ? 'Vadesiz bakiye' : 'Kullanılabilir limit';
    return _OptionRow(
      icon: card.isCredit ? Icons.credit_score_rounded : Icons.credit_card_rounded,
      title: '$bankName ${card.typeLabel}',
      subtitle: '**** ${card.last4} · $availableLabel: ${formatMoney(usable, whole: true)}',
      enabled: enabled,
      disabledNote: card.isDebit ? 'Yetersiz bakiye' : 'Yetersiz limit',
      onTap: onTap,
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.enabled,
    required this.disabledNote,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool enabled;
  final String disabledNote;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? onTap : null,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: enabled ? AppColors.surfaceMuted : const Color(0xFFF1F1F1),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: enabled ? const Color(0xFFDDE5F0) : const Color(0xFFE4E4E4)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: enabled ? AppColors.primary : AppColors.textMuted),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: enabled ? AppColors.text : AppColors.textMuted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    enabled ? subtitle : '$subtitle · $disabledNote',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: enabled ? AppColors.textSecondary : AppColors.danger,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Icon(
              enabled ? Icons.chevron_right_rounded : Icons.block_rounded,
              size: 20,
              color: enabled ? AppColors.primary : AppColors.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}
