import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/providers.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/finance/ledger.dart';
import '../../domain/realestate/property_market.dart';
import '../shared/soft_widgets.dart';

Future<void> showPurchaseSheet(BuildContext context, String propertyId) {
  return showSoftSheet<void>(context: context, builder: (_) => _PurchaseSheet(propertyId: propertyId));
}

class _PurchaseSheet extends ConsumerStatefulWidget {
  const _PurchaseSheet({required this.propertyId});

  final String propertyId;

  @override
  ConsumerState<_PurchaseSheet> createState() => _PurchaseSheetState();
}

class _PurchaseSheetState extends ConsumerState<_PurchaseSheet> {
  bool _busy = false;

  Future<void> _submit() async {
    if (_busy) return;
    setState(() => _busy = true);
    final result = await ref.read(gameSessionProvider.notifier).buyCurrentProperty();
    if (!mounted) return;
    setState(() => _busy = false);
    if (result.ok) {
      showAppSnack(context, result.message);
      Navigator.of(context).pop();
    } else {
      await showMessageDialog(context, title: 'Satın alma tamamlanamadı', body: result.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final content = session.content;
    final state = session.state;
    final property = content.propertiesById[widget.propertyId];
    if (property == null) return const SizedBox.shrink();
    final price = PropertyMarket.currentSalePrice(state, property);
    final oldLease = state.contracts.activeLease;
    final refund = oldLease?.depositKurus ?? 0;
    final available = LedgerMath.cash(state);
    final canAfford = available + refund >= price;

    return SoftSheetBody(
      title: 'Satın Alma Sözleşmesi',
      subtitle: '${property.name} · ${property.sizeM2} m² · ${property.capacityUnits} birim kapasite',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Satın alma bedeli peşin ödenir; mülkiyet şirketine geçer, kira yükümlülüğün sona erer.',
            style: AppText.small.copyWith(height: 1.4),
          ),
          const SizedBox(height: 14),
          Text(formatMoney(price, whole: true), style: AppText.numberHero),
          const SizedBox(height: 14),
          SoftCard(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Sözleşme maddeleri', style: AppText.label),
                const SizedBox(height: 8),
                _clause('Ödeme', '${formatMoney(price, whole: true)} peşin olarak ödenir.'),
                _clause('Mülkiyet devri', '${property.name} mülkiyeti ${state.company.name} adına geçer; tapu gideri yoktur.'),
                _clause('Kira sözleşmesinin sonu', 'Mevcut kira sözleşmesi tazminatsız sona erer; depozito iade edilir.'),
                _clause('Bakım', 'Bakım ve tadilat mülk sahibi olarak şirketine aittir.'),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SoftCard(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Column(
              children: [
                ValueRow(label: 'Kullanılabilir nakit', value: formatMoney(available, whole: true)),
                if (refund > 0) ValueRow(label: 'İade edilecek depozito', value: formatMoney(refund, whole: true)),
                const SoftRowDivider(vertical: 6),
                ValueRow(
                  label: 'Satın alma sonrası nakit',
                  value: formatMoney(available + refund - price, whole: true),
                  valueColor: canAfford ? null : AppColors.danger,
                  bold: true,
                ),
              ],
            ),
          ),
          if (!canAfford) ...[
            const SizedBox(height: 8),
            Text(
              'Satın alma için ${formatMoney(price - available - refund, whole: true)} daha gerekiyor.',
              style: AppText.small.copyWith(color: AppColors.danger, fontWeight: FontWeight.w600),
            ),
          ],
          const SizedBox(height: 14),
          SoftButton(
            key: const Key('buy_confirm_button'),
            label: canAfford ? 'Satın Alma Sözleşmesini Onayla' : 'Yetersiz Nakit',
            icon: Icons.home_work_outlined,
            busy: _busy,
            onPressed: _busy || !canAfford ? null : _submit,
            expand: true,
          ),
        ],
      ),
    );
  }

  Widget _clause(String title, String body) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: RichText(
        text: TextSpan(
          style: AppText.small.copyWith(color: AppColors.textSecondary, height: 1.35),
          children: [
            TextSpan(text: '$title: ', style: AppText.small.copyWith(color: AppColors.text, fontWeight: FontWeight.w700)),
            TextSpan(text: body),
          ],
        ),
      ),
    );
  }
}
