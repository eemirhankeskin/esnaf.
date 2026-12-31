import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/content/content_models.dart';
import '../../domain/entities/operations.dart';
import '../shared/brand_badge.dart';
import '../shared/pixel_illustration.dart';
import '../shared/soft_widgets.dart';
import 'product_sheet.dart';

class MarketScreen extends ConsumerStatefulWidget {
  const MarketScreen({super.key, required this.session});

  final GameSession session;

  @override
  ConsumerState<MarketScreen> createState() => _MarketScreenState();
}

class _MarketScreenState extends ConsumerState<MarketScreen> {
  int _tab = 0;
  String _category = 'all';
  bool _quickBusy = false;

  Future<void> _quickOrder() async {
    if (_quickBusy || widget.session.busy) return;
    setState(() => _quickBusy = true);
    final result = await ref.read(gameSessionProvider.notifier).quickOrder();
    if (!mounted) return;
    setState(() => _quickBusy = false);
    showAppSnack(context, result.message, error: !result.ok);
  }

  void _openProduct(String productId) {
    showSoftSheet<void>(context: context, builder: (_) => ProductSheet(productId: productId));
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final state = session.state;
    final content = session.content;
    final cash = state.finance.balance('asset.cash');
    final reserved = state.reservedCapacityUnits;
    final lowCount = content.products.where((p) => state.products[p.id]!.stockUnits <= state.products[p.id]!.minStock).length;
    final stockValue = state.products.values.fold<int>(0, (a, p) => a + p.totalCostKurus);

    return ListView(
      padding: const EdgeInsets.only(bottom: 170),
      cacheExtent: 900,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
          child: Row(
            children: [
              const Expanded(child: Text('Alışveriş ve tedarik', style: AppText.small)),
              SoftPill(formatMoney(cash, whole: true), icon: Icons.account_balance_wallet_outlined),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SoftCard(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(16)),
                          child: const Icon(Icons.inventory_2_rounded, color: AppColors.primary, size: 23),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Stok değeri', style: AppText.label),
                              const SizedBox(height: 2),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(formatMoney(stockValue, whole: true), style: AppText.numberCard),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            SoftPill('$reserved / ${state.store.capacityUnits} birim', icon: Icons.warehouse_outlined),
                            const SizedBox(height: 5),
                            Text('${state.orders.length} açık sipariş', style: AppText.small),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: SoftButton(
                            label: 'Hızlı Sipariş',
                            icon: Icons.auto_awesome_rounded,
                            dense: true,
                            variant: SoftButtonVariant.secondary,
                            busy: _quickBusy,
                            onPressed: session.busy ? null : _quickOrder,
                          ),
                        ),
                        const SizedBox(width: 8),
                        SoftPill(
                          '$lowCount düşük stok',
                          background: lowCount > 0 ? AppColors.warningSoft : AppColors.successSoft,
                          foreground: lowCount > 0 ? AppColors.warning : AppColors.success,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              SegmentedPills(
                labels: const ['Ürünler', 'Tedarik', 'Siparişler'],
                selectedIndex: _tab,
                onChanged: (i) => setState(() => _tab = i),
              ),
              const SizedBox(height: 12),
              if (_tab == 0) ..._buildProducts(content, state),
              if (_tab == 1) ..._buildSupply(content, session),
              if (_tab == 2) ..._buildOrders(session),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _buildProducts(GameContent content, dynamic state) {
    final widgets = <Widget>[];
    // Kategori seçici
    widgets.add(
      SizedBox(
        height: 38,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            _CategoryChip(label: 'Tümü', selected: _category == 'all', onTap: () => setState(() => _category = 'all')),
            for (final c in content.categories)
              _CategoryChip(
                label: c.name,
                selected: _category == c.id,
                onTap: () => setState(() => _category = c.id),
              ),
          ],
        ),
      ),
    );
    for (final category in content.categories) {
      if (_category != 'all' && _category != category.id) continue;
      final products = content.products.where((p) => p.categoryId == category.id).toList();
      widgets.add(SectionHeader(title: category.name, trailing: Text('${products.length} ürün', style: AppText.small)));
      widgets.add(
        SoftCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(
            children: [
              for (var i = 0; i < products.length; i++) ...[
                if (i > 0) const SoftRowDivider(vertical: 0),
                _ProductRow(
                  session: widget.session,
                  product: products[i],
                  onTap: () => _openProduct(products[i].id),
                ),
              ],
            ],
          ),
        ),
      );
    }
    if (widgets.length == 1) {
      widgets.add(const SoftCard(child: SoftEmptyState(icon: Icons.search_off_rounded, title: 'Ürün bulunamadı', body: 'Bu kategoride ürün yok.')));
    }
    return widgets;
  }

  List<Widget> _buildSupply(GameContent content, GameSession session) {
    final bySupplier = <String, List<SupplierOfferDef>>{};
    for (final o in content.offers) {
      bySupplier.putIfAbsent(o.supplierId, () => []).add(o);
    }
    return [
      SoftCard(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const PixelIllustration(
              assetName: 'araclar/van.png',
              fallbackIcon: Icons.local_shipping_outlined,
              width: 112,
              height: 51,
              fallbackCircle: false,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Her ürün kartında tedarikçi tekliflerini karşılaştırabilirsin. Ucuz teklifler daha uzun teslim süresi ve daha yüksek minimum sipariş ister. Hızlı Sipariş, önce en hızlı teslim eden tedarikçiyi seçer.',
                style: AppText.small.copyWith(height: 1.4),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      SoftCard(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(15)),
              child: const Icon(Icons.bakery_dining_rounded, color: AppColors.primary, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(content.bakery.name, style: AppText.bodyStrong),
                  const SizedBox(height: 3),
                  Text(
                    'Ekmek her sabah fırından otomatik gelir; stok ${content.bakery.dailyTargetStock} adede tamamlanır. '
                    'Fırın fiyatı ${formatMoney(content.bakery.unitPriceKurus)} / adet, bedel ödeme gününde kasadan düşer.',
                    style: AppText.small.copyWith(height: 1.4),
                  ),
                  const SizedBox(height: 9),
                  const Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      SoftPill('Ekmek'),
                      SoftPill.neutral('Her gün otomatik'),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      for (final supplier in content.suppliers) ...[
        Builder(builder: (context) {
          final offers = bySupplier[supplier.id] ?? const <SupplierOfferDef>[];
          final leads = offers.map((o) => o.leadTimeDays);
          final moqs = offers.map((o) => o.minOrderQty);
          return SoftCard(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (supplier.logoAsset != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: PixelIllustration(
                      assetName: supplier.logoAsset!,
                      fallbackIcon: Icons.local_shipping_outlined,
                      width: 66,
                      height: 48,
                      fallbackCircle: false,
                    ),
                  )
                else
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(color: AppColors.surfaceMuted, borderRadius: BorderRadius.circular(15)),
                    child: const Icon(Icons.local_shipping_outlined, color: AppColors.primary, size: 22),
                  ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(supplier.name, style: AppText.bodyStrong),
                      const SizedBox(height: 3),
                      Text(supplier.description, style: AppText.small),
                      const SizedBox(height: 9),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          if (offers.isNotEmpty) SoftPill('${offers.length} ürün'),
                          if (offers.isNotEmpty) SoftPill.neutral('${leads.reduce(math.min)}–${leads.reduce(math.max)} gün teslim'),
                          if (offers.isNotEmpty) SoftPill.neutral('Min. ${moqs.reduce(math.min)}+ adet'),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }),
        const SizedBox(height: 10),
      ],
    ];
  }

  List<Widget> _buildOrders(GameSession session) {
    final state = session.state;
    if (state.orders.isEmpty) {
      return [
        const SoftCard(
          child: SoftEmptyState(
            leading: PixelIllustration(
              assetName: 'nesneler/parcel.png',
              fallbackIcon: Icons.inventory_2_outlined,
              width: 92,
              height: 82,
              fallbackCircle: false,
            ),
            icon: Icons.local_shipping_outlined,
            title: 'Açık sipariş yok',
            body: 'Ürün kartından tek kalem sipariş verebilir veya yukarıdaki “Hızlı Sipariş” ile rafları doldurabilirsin.',
          ),
        ),
      ];
    }
    final orders = [...state.orders]..sort((a, b) => a.arrivalDay.compareTo(b.arrivalDay));
    final inTransit = session.state.finance.balance('asset.goodsInTransit');
    String qtyLabel(SupplierOrder order) {
      final caseSize = session.content.product(order.productId).caseSize;
      final cases = caseSize > 1 && order.quantity % caseSize == 0 ? ' (${order.quantity ~/ caseSize} koli)' : '';
      return '${order.quantity} adet$cases';
    }
    return [
      SoftCard(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
        child: Column(
          children: [
            for (var i = 0; i < orders.length; i++) ...[
              if (i > 0) const SoftRowDivider(vertical: 0),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(color: AppColors.surfaceMuted, borderRadius: BorderRadius.circular(14)),
                      child: const Icon(Icons.inventory_2_outlined, size: 20, color: AppColors.primary),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(session.content.productName(orders[i].productId), style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                          const SizedBox(height: 2),
                          Text('${qtyLabel(orders[i])}  ·  ${session.content.supplierName(orders[i].supplierId)}', style: AppText.small, maxLines: 1, overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(formatMoney(orders[i].totalCostKurus, whole: true), style: AppText.bodyStrong),
                        const SizedBox(height: 3),
                        SoftPill(session.clock.shortDateForDayNumber(orders[i].arrivalDay), padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5), fontSize: 11),
                      ],
                    ),
                  ],
                ),
              ),
            ],
            const SoftRowDivider(vertical: 4),
            ValueRow(label: 'Yoldaki malın toplam değeri', value: formatMoney(inTransit, whole: true), bold: true),
          ],
        ),
      ),
    ];
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: selected ? AppColors.primary : AppColors.surface,
            borderRadius: BorderRadius.circular(999),
            boxShadow: const [BoxShadow(color: Color(0x12506B8F), blurRadius: 14, offset: Offset(0, 6))],
          ),
          child: Text(
            label,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: selected ? Colors.white : AppColors.textSecondary),
          ),
        ),
      ),
    );
  }
}

class _ProductRow extends StatelessWidget {
  const _ProductRow({required this.session, required this.product, required this.onTap});

  final GameSession session;
  final ProductDef product;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ps = session.state.products[product.id]!;
    final low = ps.stockUnits <= ps.minStock;
    final avg = ps.averageCostKurus;
    final margin = ps.priceKurus > 0 && avg > 0 ? ((ps.priceKurus - avg) / ps.priceKurus) * 100 : null;
    final brand = session.content.brandFor(product);

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            if (product.imageAsset != null)
              PixelIllustration(
                assetName: product.imageAsset!,
                fallbackIcon: _categoryIcon(product.categoryId),
                width: 46,
                height: 42,
                fallbackCircle: false,
              )
            else
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: AppColors.primarySoft.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(14)),
                child: Icon(_categoryIcon(product.categoryId), color: AppColors.primary, size: 20),
              ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(product.name, style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                      if (brand != null) ...[
                        const SizedBox(width: 6),
                        BrandBadge(brand: brand),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    ps.stockUnits == 0
                        ? 'Stok yok  ·  min. ${ps.minStock}'
                        : 'Stok ${ps.stockUnits}${low ? ' · düşük' : ''}  ·  ort. ${formatMoney(avg)}',
                    style: AppText.small.copyWith(color: low ? AppColors.warning : AppColors.textSecondary, fontWeight: low ? FontWeight.w600 : FontWeight.w500),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(formatMoney(ps.priceKurus), style: AppText.bodyStrong),
                const SizedBox(height: 2),
                Text(
                  margin == null ? '—' : 'Marj %${margin.toStringAsFixed(0)}',
                  style: AppText.small.copyWith(color: margin == null ? AppColors.textMuted : (margin >= 15 ? AppColors.success : AppColors.warning)),
                ),
              ],
            ),
            const SizedBox(width: 2),
            const Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}

IconData _categoryIcon(String categoryId) {
  switch (categoryId) {
    case 'cat_gida':
      return Icons.bakery_dining_rounded;
    case 'cat_icecek':
      return Icons.local_drink_rounded;
    case 'cat_temizlik':
      return Icons.cleaning_services_rounded;
    case 'cat_atistirmalik':
      return Icons.cookie_rounded;
    case 'cat_temel':
      return Icons.inventory_2_rounded;
    default:
      return Icons.shopping_bag_rounded;
  }
}
