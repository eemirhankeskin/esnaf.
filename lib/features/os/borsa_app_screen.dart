import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/content/content_models.dart';
import '../../domain/entities/game_state.dart';
import '../../domain/finance/ledger.dart';
import '../../domain/market/stock_math.dart';
import '../shared/soft_widgets.dart';

/// Borsa uygulaması: hisse senetleri (dinamik fiyatlar), portföy, alım-satım
/// ve piyasa göstergeleri. Tamamen çevrimdışı ve deterministik fiyatlarla çalışır.
class BorsaAppScreen extends ConsumerStatefulWidget {
  const BorsaAppScreen({super.key, required this.session});

  final GameSession session;

  @override
  ConsumerState<BorsaAppScreen> createState() => _BorsaAppScreenState();
}

class _BorsaAppScreenState extends ConsumerState<BorsaAppScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull ?? widget.session;
    final state = session.state;
    final content = session.content;
    final portfolioValue = StockMath.portfolioValue(state, content);
    final portfolioCost = StockMath.portfolioCost(state);
    final profit = portfolioValue - portfolioCost;

    return ColoredBox(
      color: const Color(0xFFF3F5F8),
      child: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
            child: Row(
              children: [
                Expanded(child: _TabButton(label: 'Hisse', selected: _tab == 0, key: const Key('borsa_tab_0'), onTap: () => setState(() => _tab = 0))),
                const SizedBox(width: 8),
                Expanded(child: _TabButton(label: 'Piyasa', selected: _tab == 1, key: const Key('borsa_tab_1'), onTap: () => setState(() => _tab = 1))),
              ],
            ),
          ),
          Expanded(
            child: _tab == 0
                ? _stocksTab(session, content, state, portfolioValue, portfolioCost, profit)
                : _marketTab(session),
          ),
        ],
      ),
    );
  }

  Widget _stocksTab(GameSession session, GameContent content, GameState state, int portfolioValue, int portfolioCost, int profit) {
    final holdings = state.portfolio.holdings.values.where((h) => h.quantity > 0).toList();
    final cash = LedgerMath.cash(state);
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 26),
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF1E2230), Color(0xFF343B50)]),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('PORTFÖY DEĞERİ', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Colors.white60, letterSpacing: 0.7)),
              const SizedBox(height: 5),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  formatMoney(portfolioValue, whole: true),
                  key: const Key('portfolio_value'),
                  style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: Colors.white, height: 1.05),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: _PortfolioCell(label: 'Maliyet', value: formatMoney(portfolioCost, whole: true))),
                  Expanded(child: _PortfolioCell(label: 'Kâr / Zarar', value: formatSignedMoney(profit), color: profit >= 0 ? const Color(0xFF7CE0A3) : const Color(0xFFFF9A9A))),
                  Expanded(child: _PortfolioCell(label: 'Likit nakit', value: formatMoney(cash, whole: true))),
                ],
              ),
            ],
          ),
        ),
        if (holdings.isNotEmpty) ...[
          const SizedBox(height: 14),
          const Text('Portföyüm', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.textSecondary)),
          const SizedBox(height: 6),
          for (final h in holdings) ...[
            Builder(builder: (context) {
              final stock = content.stocksBySymbol[h.symbol];
              if (stock == null) return const SizedBox.shrink();
              final value = StockMath.price(state, stock) * h.quantity;
              final gain = value - h.totalCostKurus;
              return Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: InkWell(
                  key: Key('holding_${h.symbol}'),
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => _openTrade(context, h.symbol),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                    child: Row(
                      children: [
                        _SymbolBadge(symbol: h.symbol),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${h.quantity} adet ${h.symbol}', style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                              Text('Ort. ${formatMoney(h.averageCostKurus)} · Değer ${formatMoney(value, whole: true)}', style: AppText.small, maxLines: 1, overflow: TextOverflow.ellipsis),
                            ],
                          ),
                        ),
                        Text(formatSignedMoney(gain), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: gain >= 0 ? const Color(0xFF1C8F62) : AppColors.danger)),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ],
        ],
        const SizedBox(height: 12),
        const Text('Piyasadaki Hisseler', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.textSecondary)),
        const SizedBox(height: 6),
        if (content.stocks.isEmpty)
          const Padding(padding: EdgeInsets.all(20), child: Text('Borsa verisi bulunamadı.', style: AppText.meta, textAlign: TextAlign.center))
        else
          for (final stock in content.stocks) ...[
            Builder(builder: (context) {
              final price = StockMath.price(state, stock);
              final change = StockMath.dailyChangeBps(state, stock);
              final up = change >= 0;
              final held = state.portfolio.holdings[stock.symbol]?.quantity ?? 0;
              return Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: InkWell(
                  key: Key('stock_row_${stock.symbol}'),
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => _openTrade(context, stock.symbol),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: const [BoxShadow(color: Color(0x0C14213D), blurRadius: 8, offset: Offset(0, 3))]),
                    child: Row(
                      children: [
                        _SymbolBadge(symbol: stock.symbol),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(stock.name, style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                              Text(held > 0 ? '${stock.symbol} · ${stock.sector} · $held adet' : '${stock.symbol} · ${stock.sector}', style: AppText.small, maxLines: 1, overflow: TextOverflow.ellipsis),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(formatMoney(price), style: AppText.bodyStrong),
                            const SizedBox(height: 2),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(color: (up ? const Color(0xFF1C8F62) : AppColors.danger).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(99)),
                              child: Text(
                                '${up ? '+' : ''}${(change / 100).toStringAsFixed(2).replaceAll('.', ',')}%',
                                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: up ? const Color(0xFF1C8F62) : AppColors.danger),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ],
        const SizedBox(height: 6),
        const Text('Fiyatlar ekonomi göstergelerine (güven endeksi, büyüme) ve günlük piyasa dalgalanmasına göre değişir. Alım-satım anında gerçekleşir.', style: AppText.small),
      ],
    );
  }

  Widget _marketTab(GameSession session) {
    final e = session.state.economy;
    final rate = (e.policyRateBps / 100).toStringAsFixed(2).replaceAll('.', ',');
    final inflation = (e.monthlyInflationBps / 100).toStringAsFixed(2).replaceAll('.', ',');
    final fx = (e.fxMicros / 1000000).toStringAsFixed(2).replaceAll('.', ',');
    final growth = (e.gdpGrowthBps / 100).toStringAsFixed(1).replaceAll('.', ',');
    final unemployment = (e.unemploymentBps / 100).toStringAsFixed(1).replaceAll('.', ',');
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 26),
      children: [
        _MetricCard(label: 'Politika Faizi', value: '%$rate', change: 'TCMB', positive: e.policyRateBps <= 3500),
        _MetricCard(label: 'Aylık Enflasyon', value: '%$inflation', change: 'TÜFE', positive: e.monthlyInflationBps <= 200),
        _MetricCard(label: 'Dolar / TL', value: '₺$fx', change: 'Döviz', positive: true),
        _MetricCard(label: 'Tüketici Güveni', value: '${e.consumerConfidence} / 100', change: e.consumerConfidence >= 55 ? 'İyimser' : 'Temkinli', positive: e.consumerConfidence >= 55),
        _MetricCard(label: 'Büyüme', value: '%$growth', change: 'GSYH', positive: e.gdpGrowthBps >= 0),
        _MetricCard(label: 'İşsizlik', value: '%$unemployment', change: 'İşgücü', positive: e.unemploymentBps <= 900),
        _MetricCard(label: 'Tedarikçi Maliyet Endeksi', value: (e.supplierCostIndexMicros / 1000000).toStringAsFixed(3).replaceAll('.', ','), change: 'Maliyet', positive: e.supplierCostIndexMicros <= 1000000),
        _MetricCard(label: 'Talep Endeksi', value: (e.demandIndexMicros / 1000000).toStringAsFixed(3).replaceAll('.', ','), change: 'Talep', positive: e.demandIndexMicros >= 1000000),
        const SizedBox(height: 8),
        const Text('Piyasa Haberleri', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.textSecondary)),
        const SizedBox(height: 6),
        if (session.content.stocks.isEmpty)
          const Padding(padding: EdgeInsets.all(12), child: Text('Haber bulunamadı.', style: AppText.small))
        else
          for (final stock in session.content.stocks)
            Container(
              key: Key('borsa_news_${stock.symbol}'),
              margin: const EdgeInsets.only(bottom: 7),
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _SymbolBadge(symbol: stock.symbol),
                      const SizedBox(width: 9),
                      Expanded(child: Text('${stock.name} · ${stock.sector}', style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis)),
                    ],
                  ),
                  const SizedBox(height: 7),
                  for (final line in StockMath.newsFor(session.state, stock).take(2))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Text('• $line', style: AppText.small.copyWith(height: 1.3)),
                    ),
                ],
              ),
            ),
      ],
    );
  }

  void _openTrade(BuildContext context, String symbol) {
    showSoftSheet<void>(context: context, builder: (_) => _StockTradeSheet(symbol: symbol));
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({super.key, required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: selected ? const Color(0xFF1E2230) : const Color(0xFFF0F3F8), borderRadius: BorderRadius.circular(11)),
        child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: selected ? Colors.white : AppColors.textSecondary)),
      ),
    );
  }
}

class _PortfolioCell extends StatelessWidget {
  const _PortfolioCell({required this.label, required this.value, this.color});
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Colors.white60)),
        const SizedBox(height: 2),
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: color ?? Colors.white))),
      ],
    );
  }
}

class _SymbolBadge extends StatelessWidget {
  const _SymbolBadge({required this.symbol});
  final String symbol;

  @override
  Widget build(BuildContext context) {
    final colors = [
      (const Color(0xFFE1ECFF), const Color(0xFF2F6FED)),
      (const Color(0xFFDDF3E7), const Color(0xFF1F7A4D)),
      (const Color(0xFFFDF0DC), const Color(0xFFB26A00)),
      (const Color(0xFFF3E6FA), const Color(0xFF8E44AD)),
      (const Color(0xFFFBE5E7), const Color(0xFFD64545)),
    ];
    var h = 0;
    for (final c in symbol.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    final pair = colors[h % colors.length];
    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: pair.$1, borderRadius: BorderRadius.circular(10)),
      child: Text(symbol.substring(0, symbol.length > 2 ? 2 : symbol.length), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: pair.$2)),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.label, required this.value, required this.change, required this.positive});
  final String label;
  final String value;
  final String change;
  final bool positive;

  @override
  Widget build(BuildContext context) {
    final color = positive ? const Color(0xFF1C8F62) : const Color(0xFFD9565F);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: const [BoxShadow(color: Color(0x0E506B8F), blurRadius: 10, offset: Offset(0, 4))]),
      child: Row(
        children: [
          Expanded(child: Text(label, style: AppText.bodyStrong)),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(value, style: AppText.bodyStrong),
              Text(change, style: AppText.small.copyWith(color: color, fontWeight: FontWeight.w700)),
            ],
          ),
        ],
      ),
    );
  }
}

class _StockTradeSheet extends ConsumerStatefulWidget {
  const _StockTradeSheet({required this.symbol});
  final String symbol;

  @override
  ConsumerState<_StockTradeSheet> createState() => _StockTradeSheetState();
}

class _StockTradeSheetState extends ConsumerState<_StockTradeSheet> {
  final TextEditingController _qtyCtrl = TextEditingController(text: '1');
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _qtyCtrl.dispose();
    super.dispose();
  }

  int get _qty => int.tryParse(_qtyCtrl.text.trim()) ?? 0;

  void _bump(int delta) {
    final next = (_qty + delta).clamp(1, 100000);
    _qtyCtrl.text = '$next';
    _qtyCtrl.selection = TextSelection.collapsed(offset: _qtyCtrl.text.length);
    setState(() => _error = null);
  }

  Future<void> _trade({required bool buy}) async {
    if (_busy) return;
    final qty = _qty;
    if (qty <= 0) {
      setState(() => _error = 'Geçerli bir adet gir.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final controller = ref.read(gameSessionProvider.notifier);
    final result = buy ? await controller.buyStock(widget.symbol, qty) : await controller.sellStock(widget.symbol, qty);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!result.ok) _error = result.message;
    });
    if (result.ok) {
      showAppSnack(context, result.message);
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final state = session.state;
    final stock = session.content.stocksBySymbol[widget.symbol];
    if (stock == null) return const SizedBox.shrink();
    final price = StockMath.price(state, stock);
    final change = StockMath.dailyChangeBps(state, stock);
    final up = change >= 0;
    final held = state.portfolio.holdings[widget.symbol]?.quantity ?? 0;
    final qty = _qty;
    final total = price * (qty > 0 ? qty : 0);

    return SoftSheetBody(
      title: '${stock.symbol} · ${stock.name}',
      subtitle: '${stock.sector} · ${stock.description}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(color: const Color(0xFFF3F5F8), borderRadius: BorderRadius.circular(14)),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Güncel fiyat', style: AppText.label),
                      Text(formatMoney(price), style: AppText.numberCard),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: (up ? const Color(0xFF1C8F62) : AppColors.danger).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(99)),
                      child: Text(
                        '${up ? '+' : ''}${(change / 100).toStringAsFixed(2).replaceAll('.', ',')}% bugün',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: up ? const Color(0xFF1C8F62) : AppColors.danger),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text('Elindeki: $held adet', style: AppText.small),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          _PriceChartCard(
            key: Key('stock_chart_${stock.symbol}'),
            history: StockMath.history(state, stock),
            up: change >= 0,
          ),
          if (stock.dividendYieldBps > 0) ...[
            const SizedBox(height: 10),
            Container(
              key: Key('stock_dividend_${stock.symbol}'),
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: BoxDecoration(color: const Color(0xFFF0FAF4), borderRadius: BorderRadius.circular(14)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.payments_outlined, size: 16, color: Color(0xFF1C8F62)),
                      const SizedBox(width: 6),
                      const Expanded(child: Text('Temettü', style: AppLabelSmall.text)),
                      Text('30 günde bir', style: AppText.small.copyWith(fontWeight: FontWeight.w700, color: const Color(0xFF1C8F62))),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Hisse başına ${formatMoney(StockMath.dividendPerShare(stock))} · yıllık %${(stock.dividendYieldBps / 100).toStringAsFixed(2).replaceAll('.', ',')} verim · sonraki ödemeye ${StockMath.nextDividendInDays(state)} gün',
                    style: AppText.small.copyWith(height: 1.3),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          const Text('Adet', style: AppLabelSmall.text),
          const SizedBox(height: 6),
          Row(
            children: [
              _QtyButton(icon: Icons.remove_rounded, key: const Key('stock_qty_minus'), onTap: () => _bump(-1)),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  key: const Key('stock_qty_field'),
                  controller: _qtyCtrl,
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() => _error = null),
                  decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(vertical: 12)),
                ),
              ),
              const SizedBox(width: 8),
              _QtyButton(icon: Icons.add_rounded, key: const Key('stock_qty_plus'), onTap: () => _bump(1)),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(color: const Color(0xFFEEF5FF), borderRadius: BorderRadius.circular(12)),
            child: Row(
              children: [
                const Expanded(child: Text('Tahmini tutar', style: AppLabelSmall.text)),
                Text(formatMoney(total, whole: true), style: AppText.bodyStrong),
              ],
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: AppText.small.copyWith(color: AppColors.danger, fontWeight: FontWeight.w700)),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  key: const Key('stock_buy_button'),
                  onPressed: _busy ? null : () => _trade(buy: true),
                  icon: const Icon(Icons.trending_up_rounded, size: 18),
                  label: const Text('Al', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1C8F62), foregroundColor: Colors.white, minimumSize: const Size.fromHeight(46), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('stock_sell_button'),
                  onPressed: _busy ? null : () => _trade(buy: false),
                  icon: const Icon(Icons.trending_down_rounded, size: 18),
                  label: const Text('Sat', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger, side: const BorderSide(color: AppColors.danger), minimumSize: const Size.fromHeight(46), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text('Alım-satım anında gerçekleşir; kâr gelire, zarar gidere yazılır.', style: AppText.small, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          const Text('Şirket Haberleri', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.textSecondary)),
          const SizedBox(height: 5),
          for (final line in StockMath.newsFor(state, stock))
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 4, right: 6),
                    child: Icon(Icons.circle, size: 5, color: AppColors.textMuted),
                  ),
                  Expanded(child: Text(line, style: AppText.small.copyWith(height: 1.3))),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Hisse işlem kartındaki son günlerin kapanış fiyatı mini grafiği.
class _PriceChartCard extends StatelessWidget {
  const _PriceChartCard({super.key, required this.history, required this.up});

  final List<int> history;
  final bool up;

  @override
  Widget build(BuildContext context) {
    final low = history.isEmpty ? 0 : history.reduce((a, b) => a < b ? a : b);
    final high = history.isEmpty ? 0 : history.reduce((a, b) => a > b ? a : b);
    final color = up ? const Color(0xFF1C8F62) : AppColors.danger;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: BoxDecoration(color: const Color(0xFFF3F5F8), borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(child: Text('Son 15 gün', style: AppLabelSmall.text)),
              Text('${formatMoney(low)} – ${formatMoney(high)}', style: AppText.small.copyWith(fontSize: 10.5)),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 64,
            child: CustomPaint(painter: _PriceChartPainter(points: history, color: color)),
          ),
        ],
      ),
    );
  }
}

class _PriceChartPainter extends CustomPainter {
  _PriceChartPainter({required this.points, required this.color});

  final List<int> points;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2 || size.width <= 0 || size.height <= 0) return;
    var minV = points.first;
    var maxV = points.first;
    for (final p in points) {
      if (p < minV) minV = p;
      if (p > maxV) maxV = p;
    }
    final span = (maxV - minV).toDouble();
    final divisor = span < 1 ? 1.0 : span;
    final padding = 4.0;
    final usableH = size.height - padding * 2;
    final stepX = size.width / (points.length - 1);
    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final x = stepX * i;
      final y = padding + usableH - ((points[i] - minV) / divisor) * usableH;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    final fill = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.22), color.withValues(alpha: 0.02)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    final lastX = size.width;
    final lastY = padding + usableH - ((points.last - minV) / divisor) * usableH;
    canvas.drawCircle(Offset(lastX - 2, lastY), 3, Paint()..color = color);
    canvas.drawCircle(Offset(lastX - 2, lastY), 1.4, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _PriceChartPainter oldDelegate) {
    return oldDelegate.color != color || !_samePoints(oldDelegate.points, points);
  }

  bool _samePoints(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

class _QtyButton extends StatelessWidget {
  const _QtyButton({super.key, required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(color: const Color(0xFFF0F3F8), borderRadius: BorderRadius.circular(12)),
        child: Icon(icon, size: 20, color: AppColors.text),
      ),
    );
  }
}

abstract final class AppLabelSmall {
  static const text = TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textSecondary);
}
