import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/providers.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/engine/market_math.dart';
import '../shared/pixel_illustration.dart';
import '../shared/soft_widgets.dart';

class ProductSheet extends ConsumerStatefulWidget {
  const ProductSheet({super.key, required this.productId});

  final String productId;

  @override
  ConsumerState<ProductSheet> createState() => _ProductSheetState();
}

class _ProductSheetState extends ConsumerState<ProductSheet> {
  late final TextEditingController _priceCtrl;
  final Map<String, int> _quantities = {};
  String? _priceError;
  bool _savingPrice = false;
  String? _busyOfferId;

  @override
  void initState() {
    super.initState();
    final session = ref.read(gameSessionProvider).valueOrNull;
    final price = session?.state.products[widget.productId]?.priceKurus ?? 0;
    _priceCtrl = TextEditingController(text: _editablePrice(price));
  }

  @override
  void dispose() {
    _priceCtrl.dispose();
    super.dispose();
  }

  String _editablePrice(int kurus) => (kurus / 100).toStringAsFixed(2).replaceAll('.', ',');

  int? _parsePrice(String raw) {
    var normalized = raw.replaceAll('₺', '').replaceAll(' ', '').trim();
    if (normalized.isEmpty) return null;
    if (normalized.contains(',')) {
      normalized = normalized.replaceAll('.', '').replaceAll(',', '.');
    }
    final value = double.tryParse(normalized);
    if (value == null || value <= 0) return null;
    return (value * 100).round();
  }

  Future<void> _savePrice() async {
    final kurus = _parsePrice(_priceCtrl.text);
    if (kurus == null) {
      setState(() => _priceError = 'Geçerli bir fiyat gir (ör. 12,50).');
      return;
    }
    setState(() {
      _priceError = null;
      _savingPrice = true;
    });
    final result = await ref.read(gameSessionProvider.notifier).setPrice(widget.productId, kurus);
    if (!mounted) return;
    if (result.ok) {
      showAppSnack(context, result.message);
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _savingPrice = false;
      _priceError = result.message;
    });
  }

  Future<void> _order(String offerId, int quantity) async {
    if (_busyOfferId != null) return;
    setState(() => _busyOfferId = offerId);
    final result = await ref.read(gameSessionProvider.notifier).placeOrder(offerId, quantity);
    if (!mounted) return;
    setState(() => _busyOfferId = null);
    if (result.ok) {
      showAppSnack(context, result.message);
      Navigator.of(context).pop();
    } else {
      await showMessageDialog(context, title: 'Sipariş oluşturulamadı', body: result.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final content = session.content;
    final state = session.state;
    final product = content.product(widget.productId);
    final ps = state.products[widget.productId]!;
    final offers = content.offersByProduct[widget.productId] ?? const [];
    final refPrice = MarketMath.referencePrice(state, product);
    final low = ps.stockUnits <= ps.minStock;
    final avgCost = ps.averageCostKurus;

    return SoftSheetBody(
      title: product.name,
      subtitle: '${content.categoryName(product.categoryId)}  ·  Kalite ${product.quality}/100',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (product.imageAsset != null) ...[
            Center(
              child: PixelIllustration(
                assetName: product.imageAsset!,
                fallbackIcon: Icons.image_outlined,
                width: 150,
                height: 96,
                fallbackCircle: false,
              ),
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              Expanded(
                child: _MiniStat(label: 'Stok', value: '${ps.stockUnits}', warning: low),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MiniStat(label: 'Ort. maliyet', value: avgCost == 0 ? '—' : formatMoney(avgCost)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MiniStat(label: 'Piyasa referansı', value: formatMoney(refPrice)),
              ),
            ],
          ),
          if (low) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(Icons.warning_amber_rounded, color: AppColors.warning, size: 16),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    ps.stockUnits == 0
                        ? 'Stok tükendi. Sipariş vererek satışa başlayabilirsin.'
                        : 'Stok minimum seviyede (${ps.minStock} adet).',
                    style: AppText.small.copyWith(color: AppColors.warning, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 18),
          const Text('Satış fiyatı', style: AppText.cardTitle),
          const SizedBox(height: 4),
          Text(
            avgCost > 0 && avgCost < refPrice * 3
                ? 'Referansa göre ${ps.priceKurus >= refPrice ? '+' : ''}${(((ps.priceKurus - refPrice) / refPrice) * 100).toStringAsFixed(0)}%  ·  Marj ${(((ps.priceKurus - avgCost) / ps.priceKurus) * 100).clamp(-999, 999).toStringAsFixed(0)}%'
                : 'Piyasa referansı ${formatMoney(refPrice)}',
            style: AppText.small,
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _priceCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,₺ ]'))],
            style: AppText.numberCard.copyWith(fontSize: 22),
            decoration: InputDecoration(
              prefixText: '₺ ',
              prefixStyle: AppText.numberCard.copyWith(fontSize: 22, color: AppColors.primary),
              hintText: 'Örn: 12,50',
              errorText: _priceError,
              suffixIcon: IconButton(
                tooltip: 'Referans fiyatı kullan',
                onPressed: () => setState(() {
                  _priceCtrl.text = _editablePrice(refPrice);
                  _priceCtrl.selection = TextSelection.collapsed(offset: _priceCtrl.text.length);
                  _priceError = null;
                }),
                icon: const Icon(Icons.auto_fix_high_rounded, color: AppColors.textSecondary, size: 20),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SoftButton(
            label: 'Fiyatı Kaydet',
            icon: Icons.check_rounded,
            dense: true,
            busy: _savingPrice,
            onPressed: _savePrice,
            expand: true,
          ),
          const SizedBox(height: 22),
          const Text('Tedarikçi teklifleri', style: AppText.cardTitle),
          const SizedBox(height: 4),
          const Text('Fiyatlar güncel maliyet endeksine göre hesaplanır. Sipariş peşin ödenir.', style: AppText.small),
          const SizedBox(height: 10),
          for (final offer in offers) ...[
            _OfferCard(
              supplierName: offer.supplierName,
              leadTimeDays: offer.leadTimeDays,
              minOrderQty: offer.minOrderQty,
              unitPriceKurus: MarketMath.offerPrice(state, offer),
              quantity: _quantities[offer.id] ?? offer.minOrderQty,
              busy: _busyOfferId == offer.id,
              disabled: _busyOfferId != null && _busyOfferId != offer.id,
              onChanged: (value) => setState(() => _quantities[offer.id] = value),
              onOrder: () => _order(offer.id, _quantities[offer.id] ?? offer.minOrderQty),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 4),
          SoftButton(
            label: 'Kapat',
            variant: SoftButtonVariant.ghost,
            dense: true,
            onPressed: () => Navigator.of(context).pop(),
            expand: true,
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value, this.warning = false});

  final String label;
  final String value;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(color: AppColors.surfaceMuted, borderRadius: BorderRadius.circular(18)),
      child: Column(
        children: [
          FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: AppText.numberSmall.copyWith(color: warning ? AppColors.warning : AppColors.text))),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w500, color: AppColors.textSecondary), textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}

class _OfferCard extends StatelessWidget {
  const _OfferCard({
    required this.supplierName,
    required this.leadTimeDays,
    required this.minOrderQty,
    required this.unitPriceKurus,
    required this.quantity,
    required this.busy,
    required this.disabled,
    required this.onChanged,
    required this.onOrder,
  });

  final String supplierName;
  final int leadTimeDays;
  final int minOrderQty;
  final int unitPriceKurus;
  final int quantity;
  final bool busy;
  final bool disabled;
  final ValueChanged<int> onChanged;
  final VoidCallback onOrder;

  @override
  Widget build(BuildContext context) {
    final total = unitPriceKurus * quantity;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(color: AppColors.surfaceMuted, borderRadius: BorderRadius.circular(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(supplierName, style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis)),
              const SizedBox(width: 8),
              SoftPill('$leadTimeDays gün', icon: Icons.schedule_rounded, padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5), fontSize: 11),
            ],
          ),
          const SizedBox(height: 4),
          Text('Birim ${formatMoney(unitPriceKurus)}  ·  Min. $minOrderQty adet', style: AppText.small),
          const SizedBox(height: 10),
          Row(
            children: [
              _QtyButton(icon: Icons.remove_rounded, enabled: quantity > minOrderQty && !busy, onTap: () => onChanged(quantity - 1)),
              SizedBox(
                width: 40,
                child: Text('$quantity', textAlign: TextAlign.center, style: AppText.numberSmall),
              ),
              _QtyButton(icon: Icons.add_rounded, enabled: quantity < 500 && !busy, onTap: () => onChanged(quantity + 1)),
              const Spacer(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Text('Toplam', style: AppText.small),
                  Text(formatMoney(total, whole: true), style: AppText.bodyStrong),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          SoftButton(
            label: 'Sipariş Ver',
            icon: Icons.local_shipping_outlined,
            dense: true,
            variant: SoftButtonVariant.primary,
            busy: busy,
            onPressed: disabled ? null : onOrder,
            expand: true,
          ),
        ],
      ),
    );
  }
}

class _QtyButton extends StatelessWidget {
  const _QtyButton({required this.icon, required this.enabled, required this.onTap});

  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: enabled ? AppColors.surface : const Color(0xFFE3E9F2),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: enabled ? onTap : null,
        child: SizedBox(width: 36, height: 36, child: Icon(icon, size: 18, color: enabled ? AppColors.primary : AppColors.textMuted)),
      ),
    );
  }
}
