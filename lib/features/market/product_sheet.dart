import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/providers.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/engine/market_math.dart';
import '../shared/brand_badge.dart';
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
    final brand = content.brandFor(product);

    return SoftSheetBody(
      title: product.name,
      subtitle: '${brand != null ? '${brand.name} (${brandTierLabel(brand.tier)})  ·  ' : ''}'
          '${content.categoryName(product.categoryId)}  ·  Kalite ${product.quality}/100',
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
          if (product.id == content.bakery.productId) ...[
            const Text('Fırın tedariki', style: AppText.cardTitle),
            const SizedBox(height: 4),
            const Text('Ekmek tedarikçi siparişiyle değil, yerel fırından her sabah otomatik gelir.', style: AppText.small),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
              decoration: BoxDecoration(color: AppColors.surfaceMuted, borderRadius: BorderRadius.circular(20)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(13)),
                        child: const Icon(Icons.bakery_dining_rounded, color: AppColors.primary, size: 21),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(content.bakery.name, style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                            const Text('Her sabah otomatik teslimat', style: AppText.small),
                          ],
                        ),
                      ),
                      const SoftPill('Günlük'),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Stok her sabah ${content.bakery.dailyTargetStock} adede tamamlanır. Şu an ${ps.stockUnits} adet var; '
                    'fırın fiyatı ${formatMoney(content.bakery.unitPriceKurus)} / adet. Bedel ödeme gününde kasadan düşer.',
                    style: AppText.small.copyWith(height: 1.4),
                  ),
                ],
              ),
            ),
          ] else ...[
            const Text('Tedarikçi teklifleri', style: AppText.cardTitle),
            const SizedBox(height: 4),
            const Text('Fiyatlar güncel maliyet endeksine göre hesaplanır. Sipariş peşin ödenir.', style: AppText.small),
            const SizedBox(height: 10),
            for (final offer in offers) ...[
              _OfferCard(
                key: ValueKey('offer_card_${offer.id}'),
                offerId: offer.id,
                supplierName: offer.supplierName,
                leadTimeDays: offer.leadTimeDays,
                minOrderQty: offer.minOrderQty,
                maxOrderQty: content.balance.maxOrderQty,
                caseSize: product.caseSize,
                unitPriceKurus: MarketMath.offerPrice(state, offer),
                quantity: _quantities[offer.id] ?? offer.minOrderQty,
                busy: _busyOfferId == offer.id,
                disabled: _busyOfferId != null && _busyOfferId != offer.id,
                onChanged: (value) => setState(() => _quantities[offer.id] = value),
                onOrder: (value) => _order(offer.id, value),
              ),
              const SizedBox(height: 10),
            ],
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

class _OfferCard extends StatefulWidget {
  const _OfferCard({
    super.key,
    required this.offerId,
    required this.supplierName,
    required this.leadTimeDays,
    required this.minOrderQty,
    required this.maxOrderQty,
    required this.caseSize,
    required this.unitPriceKurus,
    required this.quantity,
    required this.busy,
    required this.disabled,
    required this.onChanged,
    required this.onOrder,
  });

  final String offerId;
  final String supplierName;
  final int leadTimeDays;
  final int minOrderQty;
  final int maxOrderQty;
  final int caseSize;
  final int unitPriceKurus;
  final int quantity;
  final bool busy;
  final bool disabled;
  final ValueChanged<int> onChanged;
  final ValueChanged<int> onOrder;

  @override
  State<_OfferCard> createState() => _OfferCardState();
}

class _OfferCardState extends State<_OfferCard> {
  late final TextEditingController _qtyCtrl;
  late final FocusNode _qtyFocus;
  late int _units;
  bool _byCase = false;

  int get _caseSize => widget.caseSize < 1 ? 1 : widget.caseSize;
  int get _maxUnits => widget.maxOrderQty < widget.minOrderQty ? widget.minOrderQty : widget.maxOrderQty;
  int get _minCases => (widget.minOrderQty / _caseSize).ceil();
  int get _maxCases => _maxUnits ~/ _caseSize;
  bool get _caseAvailable => _caseSize > 1 && _maxCases >= _minCases && _maxCases > 0;
  bool get _interactive => !widget.busy && !widget.disabled;
  int get _minDisplay => _byCase ? _minCases : widget.minOrderQty;
  int get _maxDisplay => _byCase ? _maxCases : _maxUnits;
  int get _displayCount => _byCase ? _units ~/ _caseSize : _units;

  @override
  void initState() {
    super.initState();
    _units = widget.quantity.clamp(widget.minOrderQty, _maxUnits).toInt();
    _qtyCtrl = TextEditingController(text: '$_units');
    _qtyFocus = FocusNode();
    _qtyFocus.addListener(() {
      if (!_qtyFocus.hasFocus) _normalize();
    });
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _qtyFocus.dispose();
    super.dispose();
  }

  void _syncText([int? count]) {
    final value = '${count ?? _displayCount}';
    if (_qtyCtrl.text == value) return;
    _qtyCtrl.value = TextEditingValue(text: value, selection: TextSelection.collapsed(offset: value.length));
  }

  void _applyCount(int count) {
    final clamped = count.clamp(_minDisplay, _maxDisplay).toInt();
    final units = _byCase ? clamped * _caseSize : clamped;
    if (units == _units) return;
    setState(() => _units = units);
    widget.onChanged(units);
  }

  void _step(int delta) {
    final parsed = int.tryParse(_qtyCtrl.text.trim());
    final base = parsed == null ? _displayCount : parsed.clamp(_minDisplay, _maxDisplay).toInt();
    final next = (base + delta).clamp(_minDisplay, _maxDisplay).toInt();
    _applyCount(next);
    _syncText(next);
  }

  void _onTextChanged(String raw) {
    final parsed = int.tryParse(raw.trim());
    if (parsed == null || parsed <= 0) return;
    if (parsed < _minDisplay || parsed > _maxDisplay) return;
    _applyCount(parsed);
  }

  void _normalize() {
    final parsed = int.tryParse(_qtyCtrl.text.trim());
    final count = (parsed == null || parsed <= 0) ? _minDisplay : parsed.clamp(_minDisplay, _maxDisplay).toInt();
    final units = _byCase ? count * _caseSize : count;
    if (units != _units) {
      setState(() => _units = units);
      widget.onChanged(units);
    }
    _syncText(count);
  }

  void _setMode(bool byCase) {
    if (byCase == _byCase) return;
    if (byCase && !_caseAvailable) return;
    _normalize();
    final nextUnits = byCase
        ? ((_units / _caseSize).ceil().clamp(_minCases, _maxCases).toInt()) * _caseSize
        : _units.clamp(widget.minOrderQty, _maxUnits).toInt();
    setState(() {
      _byCase = byCase;
      _units = nextUnits;
    });
    widget.onChanged(nextUnits);
    _syncText(byCase ? nextUnits ~/ _caseSize : nextUnits);
  }

  void _submitOrder() {
    _normalize();
    _qtyFocus.unfocus();
    widget.onOrder(_units);
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.unitPriceKurus * _units;
    final decEnabled = _interactive && _displayCount > _minDisplay;
    final incEnabled = _interactive && _displayCount < _maxDisplay;
    final priceLine = _byCase
        ? 'Koli ${formatMoney(widget.unitPriceKurus * _caseSize)} ($_caseSize adet)  ·  Min. $_minCases koli'
        : 'Birim ${formatMoney(widget.unitPriceKurus)}  ·  Min. ${widget.minOrderQty} adet';
    final countLabel = _byCase ? '${_units ~/ _caseSize} koli ($_units adet)' : '$_units adet';

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(color: AppColors.surfaceMuted, borderRadius: BorderRadius.circular(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(widget.supplierName, style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis)),
              const SizedBox(width: 8),
              SoftPill('${widget.leadTimeDays} gün', icon: Icons.schedule_rounded, padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5), fontSize: 11),
            ],
          ),
          const SizedBox(height: 4),
          Text(priceLine, style: AppText.small),
          if (_caseAvailable) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                _ModeChip(
                  key: Key('offer_unit_${widget.offerId}'),
                  label: 'Adet',
                  selected: !_byCase,
                  onTap: _interactive ? () => _setMode(false) : null,
                ),
                const SizedBox(width: 6),
                _ModeChip(
                  key: Key('offer_case_${widget.offerId}'),
                  label: 'Koli · $_caseSize adet',
                  selected: _byCase,
                  onTap: _interactive ? () => _setMode(true) : null,
                ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              _QtyButton(
                key: Key('offer_qty_dec_${widget.offerId}'),
                icon: Icons.remove_rounded,
                enabled: decEnabled,
                onTap: () => _step(-1),
              ),
              const SizedBox(width: 6),
              Container(
                width: 76,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _interactive ? AppColors.surface : const Color(0xFFE3E9F2),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: TextField(
                  key: Key('offer_qty_field_${widget.offerId}'),
                  controller: _qtyCtrl,
                  focusNode: _qtyFocus,
                  enabled: _interactive,
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
                  style: AppText.numberSmall,
                  decoration: const InputDecoration(
                    isDense: true,
                    filled: false,
                    contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                  ),
                  onChanged: _onTextChanged,
                  onSubmitted: (_) => _normalize(),
                ),
              ),
              const SizedBox(width: 6),
              _QtyButton(
                key: Key('offer_qty_inc_${widget.offerId}'),
                icon: Icons.add_rounded,
                enabled: incEnabled,
                onTap: () => _step(1),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text('Toplam · $countLabel', style: AppText.small),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(formatMoney(total, whole: true), style: AppText.bodyStrong),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SoftButton(
            key: Key('offer_order_${widget.offerId}'),
            label: 'Sipariş Ver',
            icon: Icons.local_shipping_outlined,
            dense: true,
            variant: SoftButtonVariant.primary,
            busy: widget.busy,
            onPressed: widget.disabled ? null : _submitOrder,
            expand: true,
          ),
        ],
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({super.key, required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.surface,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _QtyButton extends StatelessWidget {
  const _QtyButton({super.key, required this.icon, required this.enabled, required this.onTap});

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
