import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../core/game_clock.dart';
import '../../core/money.dart';
import '../../domain/entities/finance.dart';
import '../../domain/engine/market_math.dart';
import '../../domain/finance/bank_math.dart';
import '../../domain/finance/iban_math.dart';
import '../../domain/finance/ledger.dart';
import '../../domain/finance/mail_payment.dart';
import 'bank_cards_section.dart';
import '../finance/bank_sheets.dart';
import '../finance/banking_sheets.dart';
import '../shared/soft_widgets.dart';
import 'iban_transfer_sheet.dart';

/// Tarım Bankası arayüz renkleri (TarimBank.pdf referansı).
const tarimRed = Color(0xFFD64545);
const tarimRedDark = Color(0xFF9B2C2C);
const tarimGold = Color(0xFFF6D27A);
const tarimCream = Color(0xFFF3F5EA);
const tarimOrange = Color(0xFFFBE7C6);
const tarimSoftRed = Color(0xFFFBE5E7);
const tarimInk = Color(0xFF1F2A21);
const tarimMuted = Color(0xFF6E7B6E);

String _tl(int kurus) => '${formatMoney(kurus, whole: true).replaceAll('₺', '')} TL';

/// Tarım Bankası uygulaması: solda kırmızı finans menüsü, sağda krem zemin
/// üzerinde net varlık grafiği, Kasa/Stok/Borç kartları ve yaklaşan ödemeler.
/// Sekmeler: Özet, Kredi, Tablolar, İşlemler, Banka/POS.
class TarimBankAppScreen extends ConsumerStatefulWidget {
  const TarimBankAppScreen({super.key, required this.session, this.initialTransfer});

  final GameSession session;
  final PendingBankTransfer? initialTransfer;

  @override
  ConsumerState<TarimBankAppScreen> createState() => _TarimBankAppScreenState();
}

class _TarimBankAppScreenState extends ConsumerState<TarimBankAppScreen> {
  static const bankId = 'bank_tarim';
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    final transfer = widget.initialTransfer;
    if (transfer != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        showIbanTransferSheet(context, bankId: bankId, prefill: transfer);
      });
    }
  }

  Future<void> _repay(Loan loan) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Kredi kapatılsın mı?',
      body: 'Kalan ${loan.remainingInstallments} taksit ve ${formatMoney(loan.totalOutstandingKurus, whole: true)} borç tek seferde kapatılır.',
      confirmLabel: 'Kapat',
    );
    if (!ok || !mounted) return;
    final result = await ref.read(gameSessionProvider.notifier).repayLoan(loan.id);
    if (!mounted) return;
    showAppSnack(context, result.message, error: !result.ok);
  }

  Future<void> _withdraw(Deposit deposit) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Mevduat erken bozdurulsun mu?',
      body: '${formatMoney(deposit.principalKurus, whole: true)} anapara kasaya dönecek; tahakkuk etmiş ${formatMoney(deposit.accruedInterestKurus, whole: true)} faiz kaybedilecek.',
      confirmLabel: 'Bozdur',
    );
    if (!ok || !mounted) return;
    final result = await ref.read(gameSessionProvider.notifier).withdrawDeposit(deposit.id);
    if (!mounted) return;
    showAppSnack(context, result.message, error: !result.ok);
  }

  Future<void> _applyPos() async {
    final result = await ref.read(gameSessionProvider.notifier).applyPos(bankId);
    if (!mounted) return;
    showAppSnack(context, result.message, error: !result.ok);
  }

  Future<void> _openAccount() async {
    final result = await ref.read(gameSessionProvider.notifier).openDemandAccount(bankId);
    if (!mounted) return;
    showAppSnack(context, result.message, error: !result.ok);
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull ?? widget.session;
    final state = session.state;
    final netAssets = LedgerMath.netAssets(state);
    final totalAssets = LedgerMath.totalAssets(state);
    final totalLiabilities = LedgerMath.totalLiabilities(state);

    return ColoredBox(
      color: tarimCream,
      child: Column(
        children: [
          // Üst kırmızı özet başlığı: banka kimliği ve net varlık
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [tarimRed, tarimRedDark],
              ),
            ),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 42,
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(10)),
                      child: const Icon(Icons.agriculture_rounded, size: 19, color: Colors.white),
                    ),
                    const SizedBox(width: 9),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Tarım Bankası', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white)),
                          Text('Tarım ve esnaf bankacılığı', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFFFADCDC))),
                        ],
                      ),
                    ),
                    Container(
                      width: 34,
                      height: 42,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white70, width: 1.4)),
                      child: const Text('Ben', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Colors.white)),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text('Net varlık', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFFFADCDC))),
                    const SizedBox(width: 8),
                    Expanded(
                      // Net varlık kırılımı: vadesiz hesaptaki para varlıklar içinde yer alır.
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          'Varlıklar ${_tl(totalAssets)} · Borçlar ${_tl(totalLiabilities)}',
                          key: const Key('tarim_net_assets_breakdown'),
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFFFADCDC)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _tl(netAssets),
                    key: const Key('tarim_net_assets'),
                    style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: Colors.white, height: 1.05),
                  ),
                ),
              ],
            ),
          ),
          // Sekme düğmeleri: 3 sütun x 2 satır, tümü görünür ve rahat dokunulur
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 2),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final itemWidth = (constraints.maxWidth - 16) / 3;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _NavItem(index: 0, label: 'Özet', icon: Icons.dashboard_rounded, selected: _tab == 0, width: itemWidth, onTap: () => setState(() => _tab = 0)),
                    _NavItem(index: 1, label: 'Kredi', icon: Icons.request_quote_outlined, selected: _tab == 1, width: itemWidth, onTap: () => setState(() => _tab = 1)),
                    _NavItem(index: 2, label: 'Tablolar', icon: Icons.table_chart_outlined, selected: _tab == 2, width: itemWidth, onTap: () => setState(() => _tab = 2)),
                    _NavItem(index: 3, label: 'İşlemler', icon: Icons.swap_vert_rounded, selected: _tab == 3, width: itemWidth, onTap: () => setState(() => _tab = 3)),
                    _NavItem(index: 4, label: 'Banka/POS', icon: Icons.account_balance_outlined, selected: _tab == 4, width: itemWidth, onTap: () => setState(() => _tab = 4)),
                    _NavItem(index: 5, label: 'Kartlar', icon: Icons.credit_card_rounded, selected: _tab == 5, width: itemWidth, onTap: () => setState(() => _tab = 5)),
                  ],
                );
              },
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
              children: switch (_tab) {
                1 => _loanTab(session),
                2 => _tablesTab(session),
                3 => _transactionsTab(session),
                4 => _bankPosTab(session),
                5 => _cardsTab(session),
                _ => _overviewTab(session),
              },
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Özet
  // ---------------------------------------------------------------------------
  List<Widget> _overviewTab(GameSession session) {
    final state = session.state;
    final content = session.content;
    final clock = session.clock;
    final netAssets = LedgerMath.netAssets(state);
    final reports = state.reports;
    final points = reports.isEmpty
        ? <int>[netAssets, netAssets]
        : reports.sublist(math.max(0, reports.length - 7)).map((r) => r.netAssetsKurus).toList();
    if (points.length == 1) points.add(points.first);
    DateTime firstDay;
    DateTime lastDay;
    if (reports.isEmpty) {
      firstDay = clock.dateForUpcoming(math.max(0, state.day - 6));
      lastDay = clock.dateForUpcoming(state.day);
    } else {
      final slice = reports.sublist(math.max(0, reports.length - 7));
      firstDay = clock.dateForDayNumber(slice.first.day);
      lastDay = clock.dateForDayNumber(slice.last.day);
    }
    String dateLabel(DateTime d) => '${d.day} ${GameClock.monthNames[d.month - 1].substring(0, 3)}';

    final kasa = LedgerMath.cash(state);
    final stok = state.finance.balance(Accounts.inventory);
    final borc = LedgerMath.totalLiabilities(state);
    final upcoming = _upcomingPayments(session);

    return [
      // Net varlık, son 7 gün
      _Tcard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Net varlık, son 7 gün', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: tarimInk)),
            const SizedBox(height: 12),
            SizedBox(
              height: 132,
              child: CustomPaint(painter: _NetWorthPainter(points)),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text('${dateLabel(firstDay)}: ${_tl(points.first)}', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: tarimMuted)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text('${dateLabel(lastDay)}: ${_tl(points.last)}', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: tarimInk)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(child: _KpiCard(label: 'Kasa', value: kasa, background: Colors.white)),
          const SizedBox(width: 8),
          Expanded(child: _KpiCard(label: 'Stok', value: stok, background: Colors.white)),
          const SizedBox(width: 8),
          Expanded(child: _KpiCard(label: 'Borç', value: borc, background: tarimOrange)),
        ],
      ),
      const SizedBox(height: 12),
      // Bu bankadaki vadesiz hesap bakiyesi (diğer bankalardan bağımsız)
      _Tcard(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Builder(builder: (context) {
          final hasAccount = state.banking.hasAccount(bankId);
          final balance = state.banking.demandOf(bankId);
          return Row(
            children: [
              const Icon(Icons.account_balance_wallet_rounded, size: 19, color: tarimRed),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Tarım Bankası vadesiz hesabı', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: tarimInk)),
                    Text(
                      hasAccount ? 'Bu bankadaki bakiye' : 'Hesap henüz açılmadı; diğer bankalardan bağımsızdır.',
                      style: const TextStyle(fontSize: 11, color: tarimMuted),
                    ),
                  ],
                ),
              ),
              if (hasAccount)
                Text(
                  _tl(balance),
                  key: const Key('tarim_demand_balance'),
                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: tarimInk),
                )
              else
                SizedBox(
                  height: 38,
                  child: FilledButton(
                    onPressed: _openAccount,
                    style: FilledButton.styleFrom(backgroundColor: tarimRed, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 10), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9))),
                    child: const Text('Hesap Aç', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                  ),
                ),
            ],
          );
        }),
      ),
      const SizedBox(height: 12),
      _Tcard(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Yaklaşan ödemeler', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: tarimInk)),
            const SizedBox(height: 4),
            if (upcoming.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: Text('Yakın vadede planlı ödeme yok.', style: TextStyle(fontSize: 12.5, color: tarimMuted)),
              )
            else
              for (var i = 0; i < upcoming.length; i++) ...[
                if (i > 0) const Divider(height: 1, color: Color(0xFFEDF0E6)),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${upcoming[i].title}, ${upcoming[i].dateLabel}',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: tarimMuted),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(_tl(upcoming[i].amountKurus), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: tarimInk)),
                    ],
                  ),
                ),
              ],
          ],
        ),
      ),
      const SizedBox(height: 12),
      Text(
        '${state.store.name} · ${content.location(state.store.locationId).name} · ${_tl(netAssets)} net varlık',
        style: const TextStyle(fontSize: 11.5, color: tarimMuted),
        textAlign: TextAlign.center,
      ),
    ];
  }

  List<_PayRow> _upcomingPayments(GameSession session) {
    final state = session.state;
    final content = session.content;
    final clock = session.clock;
    final openDate = clock.dateForUpcoming(state.day);
    final payDay = openDate.day <= content.balance.payDay
        ? DateTime.utc(openDate.year, openDate.month, content.balance.payDay)
        : DateTime.utc(openDate.year, openDate.month + 1, content.balance.payDay);
    String dateLabel(DateTime d) => '${d.day} ${GameClock.monthNames[d.month - 1].substring(0, 3)}';
    final payDate = dateLabel(payDay);
    final rows = <_PayRow>[];

    final wages = state.employees.fold<int>(0, (a, e) => a + e.salaryKurus);
    if (wages > 0) rows.add(_PayRow(title: 'Maaşlar', dateLabel: payDate, amountKurus: wages));
    final rent = MarketMath.monthlyRent(state, content);
    if (rent > 0) rows.add(_PayRow(title: 'Dükkân kirası', dateLabel: payDate, amountKurus: rent));
    final bakery = math.max(0, -state.finance.balance(Accounts.bakeryPayable));
    if (bakery > 0) rows.add(_PayRow(title: 'Fırın borcu', dateLabel: payDate, amountKurus: bakery));
    for (final loan in state.finance.loans) {
      final days = loan.nextDueDay - state.day;
      final overdue = days <= 0;
      rows.add(_PayRow(
        title: 'Kredi taksiti',
        dateLabel: dateLabel(clock.dateForDayNumber(loan.nextDueDay)),
        amountKurus: overdue ? loan.totalOutstandingKurus : loan.installmentKurus,
      ));
    }
    return rows.take(5).toList();
  }

  // ---------------------------------------------------------------------------
  // Kredi
  // ---------------------------------------------------------------------------
  List<Widget> _loanTab(GameSession session) {
    final state = session.state;
    final content = session.content;
    final bank = content.banksById[bankId]!;
    final limit = BankMath.bankLoanLimit(state, content, bank);
    final loans = state.finance.loans.where((l) => l.bankId == bankId).toList();
    final score = state.finance.creditScore;

    return [
      _Tcard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Kredi notun', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: tarimMuted)),
            const SizedBox(height: 2),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('$score', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: tarimRed, height: 1)),
                const Padding(padding: EdgeInsets.only(left: 4, bottom: 3), child: Text('/ 1900', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: tarimMuted))),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(value: (score / 1900).clamp(0.0, 1.0), minHeight: 6, backgroundColor: tarimSoftRed, valueColor: const AlwaysStoppedAnimation<Color>(tarimRed)),
            ),
            const SizedBox(height: 12),
            Text('${bank.name} kullanılabilir kredi limiti: ${_tl(limit)}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: tarimInk)),
          ],
        ),
      ),
      const SizedBox(height: 12),
      SizedBox(
        height: 52,
        child: FilledButton.icon(
          key: const Key('bank_loan_apply_button'),
          onPressed: () => showLoanSheet(context, bankId: bankId),
          icon: const Icon(Icons.request_quote_outlined, size: 18),
          label: const Text('Kredi Al', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
          style: FilledButton.styleFrom(backgroundColor: tarimRed, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))),
        ),
      ),
      const SizedBox(height: 12),
      const Padding(
        padding: EdgeInsets.only(left: 2, bottom: 6),
        child: Text('Kredilerim', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: tarimInk)),
      ),
      if (loans.isEmpty)
        _Tcard(child: const Text('Bu bankada aktif kredin yok.', style: TextStyle(fontSize: 13, color: tarimMuted)))
      else
        for (final loan in loans) ...[
          _LoanCard(loan: loan, session: session, onRepay: () => _repay(loan)),
          const SizedBox(height: 12),
        ],
    ];
  }

  List<Widget> _cardsTab(GameSession session) {
    return [
      BankCardsSection(bankId: bankId, primary: tarimRed, accent: tarimGold),
    ];
  }

  // ---------------------------------------------------------------------------
  // Tablolar
  // ---------------------------------------------------------------------------
  List<Widget> _tablesTab(GameSession session) {
    final state = session.state;
    final fin = state.finance;
    int sum(Iterable<String> accounts) => accounts.fold<int>(0, (a, acc) => a + fin.balance(acc));
    final sales = fin.balance(Accounts.sales);
    final cogs = fin.balance(Accounts.cogs);
    final gross = sales - cogs;
    final otherExpenses = Accounts.expenseAccounts.where((a) => a != Accounts.cogs).fold<int>(0, (a, acc) => a + fin.balance(acc));
    final net = gross - otherExpenses;
    final totalAssets = sum(Accounts.assetAccounts);
    final totalLiabilities = -sum(Accounts.liabilityAccounts);
    final equity = LedgerMath.totalEquity(state);
    final last = state.lastReport;

    return [
      _Tcard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Gelir Tablosu', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: tarimInk)),
            const SizedBox(height: 2),
            Text(last == null ? 'Henüz günlük rapor yok; tablo birikimli değerleri gösterir.' : 'Son rapor: ${session.clock.shortDateForDayNumber(last.day)}', style: const TextStyle(fontSize: 11.5, color: tarimMuted)),
            const SizedBox(height: 12),
            _TableRow(label: 'Satış geliri', value: _tl(sales)),
            _TableRow(label: 'Satılan malın maliyeti', value: '-${_tl(cogs)}'),
            const Divider(height: 16, color: Color(0xFFEDF0E6)),
            _TableRow(label: 'Brüt kâr', value: _tl(gross), bold: true),
            _TableRow(label: 'Faaliyet giderleri', value: '-${_tl(otherExpenses)}'),
            const Divider(height: 16, color: Color(0xFFEDF0E6)),
            _TableRow(label: 'Net kâr', value: _tl(net), bold: true, color: net >= 0 ? tarimRed : const Color(0xFFB4453C)),
          ],
        ),
      ),
      const SizedBox(height: 12),
      _Tcard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Bilanço', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: tarimInk)),
            const SizedBox(height: 12),
            _TableRow(label: 'Toplam varlıklar', value: _tl(totalAssets), bold: true),
            _TableRow(label: 'Kasa', value: _tl(fin.balance(Accounts.cash))),
            _TableRow(label: 'Stok değeri', value: _tl(fin.balance(Accounts.inventory))),
            _TableRow(label: 'Vadeli mevduat', value: _tl(fin.balance(Accounts.deposits))),
            _TableRow(label: 'Gayrimenkul', value: _tl(fin.balance(Accounts.property))),
            const Divider(height: 16, color: Color(0xFFEDF0E6)),
            _TableRow(label: 'Toplam borçlar', value: _tl(totalLiabilities)),
            _TableRow(label: 'Özkaynak', value: _tl(equity), bold: true, color: tarimRed),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(color: tarimSoftRed.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(10)),
              child: Row(
                children: [
                  const Icon(Icons.check_circle_outline_rounded, size: 15, color: tarimRed),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      LedgerMath.netAssets(state) == equity ? 'Bilanço dengeli: Varlıklar = Borçlar + Özkaynak' : 'Bilanço kontrol edilmeli',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: tarimRed),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ];
  }

  // ---------------------------------------------------------------------------
  // İşlemler
  // ---------------------------------------------------------------------------
  List<Widget> _transactionsTab(GameSession session) {
    final txs = session.state.finance.recentTransactions.take(20).toList();
    if (txs.isEmpty) {
      return [
        _Tcard(
          child: const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Text('Henüz işlem yok. Sipariş, satış, ödeme ve transferler burada listelenir.', style: TextStyle(fontSize: 13, color: tarimMuted), textAlign: TextAlign.center),
          ),
        ),
      ];
    }
    return [
      _Tcard(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Son İşlemler', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: tarimInk)),
            const SizedBox(height: 4),
            for (var i = 0; i < txs.length; i++) ...[
              if (i > 0) const Divider(height: 1, color: Color(0xFFEDF0E6)),
              Builder(builder: (context) {
                final tx = txs[i];
                final delta = tx.cashDeltaKurus;
                final outgoing = delta < 0;
                final amountText = delta == 0 ? _tl(tx.amountKurus) : (outgoing ? '-${_tl(-delta)}' : '+${_tl(delta)}');
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(tx.description, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: tarimInk), maxLines: 1, overflow: TextOverflow.ellipsis),
                            Text(session.clock.shortDateForDayNumber(tx.day == 0 ? 1 : tx.day), style: const TextStyle(fontSize: 11, color: tarimMuted)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(amountText, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: outgoing ? const Color(0xFFB4453C) : tarimRed)),
                    ],
                  ),
                );
              }),
            ],
          ],
        ),
      ),
    ];
  }

  // ---------------------------------------------------------------------------
  // Banka / POS
  // ---------------------------------------------------------------------------
  List<Widget> _bankPosTab(GameSession session) {
    final state = session.state;
    final content = session.content;
    final bank = content.banksById[bankId]!;
    final hasAccount = state.banking.hasAccount(bankId);
    final balance = state.banking.demandOf(bankId);
    final iban = IbanMath.ibanFor(seed: state.seed, bankId: bankId);
    final deposits = state.finance.deposits.where((d) => d.bankId == bankId).toList();
    final activePos = state.banking.posBankId == bankId;
    final otherPos = state.banking.posBankId != null && !activePos;
    final commission = BankMath.posCommissionBps(state, bank);

    return [
      const Padding(
        padding: EdgeInsets.only(left: 2, bottom: 6),
        child: Text('Hesaplar', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: tarimInk)),
      ),
      _Tcard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.account_balance_rounded, size: 18, color: tarimRed),
                const SizedBox(width: 7),
                const Expanded(child: Text('Vadesiz hesap', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: tarimInk))),
                if (hasAccount) Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: tarimSoftRed, borderRadius: BorderRadius.circular(99)), child: const Text('Aktif', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: tarimRed))),
              ],
            ),
            const SizedBox(height: 12),
            const Text('Kullanılabilir bakiye', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: tarimMuted)),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(hasAccount ? _tl(balance) : '—', style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800, color: tarimInk, height: 1.05)),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
              decoration: BoxDecoration(color: tarimCream, borderRadius: BorderRadius.circular(9)),
              child: Row(
                children: [
                  const Text('IBAN', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: tarimMuted, letterSpacing: 0.4)),
                  const SizedBox(width: 7),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        hasAccount ? IbanMath.format(iban) : 'Hesap açınca oluşturulur',
                        key: const Key('bank_iban_bank_tarim'),
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: tarimInk, letterSpacing: 0.3),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (!hasAccount) ...[
              const SizedBox(height: 10),
              SizedBox(
                height: 46,
                child: FilledButton.icon(
                  key: const Key('bank_open_account_button_bank_tarim'),
                  onPressed: () async {
                    final result = await ref.read(gameSessionProvider.notifier).openDemandAccount(bankId);
                    if (!mounted) return;
                    showAppSnack(context, result.message, error: !result.ok);
                  },
                  icon: const Icon(Icons.add_card_rounded, size: 17),
                  label: const Text('Vadesiz Hesap Aç', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                  style: FilledButton.styleFrom(backgroundColor: tarimRed, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11))),
                ),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: _ActionBtn(
              key: const Key('bank_send_button_bank_tarim'),
              icon: Icons.send_rounded,
              label: 'Para Gönder',
              filled: true,
              onTap: hasAccount ? () => showIbanTransferSheet(context, bankId: bankId) : null,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _ActionBtn(
              key: const Key('bank_own_transfer_button_bank_tarim'),
              icon: Icons.swap_horiz_rounded,
              label: 'Transfer',
              onTap: hasAccount ? () => showTransferSheet(context, fromBankId: bankId) : null,
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: _ActionBtn(
              key: const Key('bank_deposit_cash_button_bank_tarim'),
              icon: Icons.add_circle_outline_rounded,
              label: 'Para Yatır',
              onTap: hasAccount ? () => showCashSheet(context, bankId: bankId, depositToBank: true) : null,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _ActionBtn(
              key: const Key('bank_withdraw_cash_button_bank_tarim'),
              icon: Icons.remove_circle_outline_rounded,
              label: 'Para Çek',
              onTap: hasAccount ? () => showCashSheet(context, bankId: bankId, depositToBank: false) : null,
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      const Padding(
        padding: EdgeInsets.only(left: 2, bottom: 6),
        child: Text('Vadeli mevduat', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: tarimInk)),
      ),
      _Tcard(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(child: Text('Vade sonunda anapara ve faiz vadesiz hesaba döner.', style: TextStyle(fontSize: 12, color: tarimMuted))),
                const SizedBox(width: 8),
                SizedBox(
                  height: 42,
                  child: FilledButton(
                    key: const Key('bank_deposit_open_button'),
                    onPressed: () => showDepositSheet(context, bankId: bankId),
                    style: FilledButton.styleFrom(backgroundColor: tarimRed, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 10), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                    child: const Text('Mevduat Aç', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
            for (final d in deposits) ...[
              const Divider(height: 18, color: Color(0xFFEDF0E6)),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_tl(d.principalKurus), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: tarimInk)),
                        Text('${formatRateBps(d.annualRateBps)} yıllık · ${math.max(0, d.maturityDay - state.day)} gün kaldı', style: const TextStyle(fontSize: 11.5, color: tarimMuted)),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => _withdraw(d),
                    style: TextButton.styleFrom(foregroundColor: const Color(0xFFB4453C), padding: EdgeInsets.zero, minimumSize: const Size(50, 32)),
                    child: const Text('Bozdur', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 12),
      const Padding(
        padding: EdgeInsets.only(left: 2, bottom: 6),
        child: Text('POS', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: tarimInk)),
      ),
      _Tcard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(child: Text('Kartlı satış POS hizmeti', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: tarimInk))),
                if (activePos) Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: tarimSoftRed, borderRadius: BorderRadius.circular(99)), child: const Text('Aktif', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: tarimRed))),
              ],
            ),
            const SizedBox(height: 12),
            _TableRow(label: 'Kart komisyonu', value: formatRateBps(commission)),
            _TableRow(label: 'Aylık POS ücreti', value: bank.posMonthlyFeeKurus == 0 ? 'Yok' : _tl(bank.posMonthlyFeeKurus)),
            _TableRow(label: 'Hesaba geçiş', value: bank.posSettlementDays == 0 ? 'Aynı gün' : '${bank.posSettlementDays} gün sonra'),
            const SizedBox(height: 12),
            if (activePos)
              const Text('Kartlı satış gelirleri bu bankanın vadesiz hesabına aktarılır.', style: TextStyle(fontSize: 12, color: tarimMuted))
            else
              SizedBox(
                height: 46,
                child: FilledButton.icon(
                  key: const Key('bank_pos_apply_button'),
                  onPressed: _applyPos,
                  icon: const Icon(Icons.point_of_sale_rounded, size: 17),
                  label: Text(otherPos ? 'POS’u Bu Bankaya Taşı' : 'POS Başvurusu Yap', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                  style: FilledButton.styleFrom(backgroundColor: tarimRed, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11))),
                ),
              ),
            if (otherPos) ...[
              const SizedBox(height: 12),
              Text('Şu an POS hizmetin ${content.bankName(state.banking.posBankId!)} üzerinden yürüyor.', style: const TextStyle(fontSize: 11.5, color: tarimMuted)),
            ],
          ],
        ),
      ),
    ];
  }
}

class _PayRow {
  const _PayRow({required this.title, required this.dateLabel, required this.amountKurus});
  final String title;
  final String dateLabel;
  final int amountKurus;
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.index,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    required this.width,
  });

  final int index;
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: Key('tarim_nav_$index'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: width,
        height: 42,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? tarimRed : Colors.white,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: selected ? tarimRed : const Color(0xFFDCE3D5)),
          boxShadow: selected
              ? const [BoxShadow(color: Color(0x33D64545), blurRadius: 8, offset: Offset(0, 3))]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 16, color: selected ? Colors.white : tarimMuted),
            const SizedBox(width: 8),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: selected ? Colors.white : tarimInk),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tcard extends StatelessWidget {
  const _Tcard({required this.child, this.padding = const EdgeInsets.all(16)});
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE7ECDF)),
        boxShadow: const [BoxShadow(color: Color(0x0F1F2A21), blurRadius: 12, offset: Offset(0, 4))],
      ),
      child: child,
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({required this.label, required this.value, required this.background});
  final String label;
  final int value;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 80,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: tarimMuted)),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(_tl(value), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: tarimInk, height: 1.05)),
          ),
        ],
      ),
    );
  }
}

class _TableRow extends StatelessWidget {
  const _TableRow({required this.label, required this.value, this.bold = false, this.color});
  final String label;
  final String value;
  final bool bold;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5.5),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: TextStyle(fontSize: 12.5, fontWeight: bold ? FontWeight.w800 : FontWeight.w500, color: bold ? tarimInk : tarimMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          const SizedBox(width: 8),
          Text(value, style: TextStyle(fontSize: 12.5, fontWeight: bold ? FontWeight.w800 : FontWeight.w600, color: color ?? tarimInk)),
        ],
      ),
    );
  }
}

class _ActionBtn extends StatelessWidget {
  const _ActionBtn({super.key, required this.icon, required this.label, required this.onTap, this.filled = false});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final bg = filled ? (enabled ? tarimRed : tarimRed.withValues(alpha: 0.4)) : Colors.white;
    final fg = filled ? Colors.white : (enabled ? tarimRed : tarimMuted);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: filled ? null : Border.all(color: const Color(0xFFDCE3D5)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 16, color: fg),
            const SizedBox(width: 5),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: fg)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoanCard extends StatelessWidget {
  const _LoanCard({required this.loan, required this.session, required this.onRepay});
  final Loan loan;
  final GameSession session;
  final VoidCallback onRepay;

  @override
  Widget build(BuildContext context) {
    final days = loan.nextDueDay - session.state.day;
    final overdue = days <= 0;
    return _Tcard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('${session.content.bankName(loan.bankId)} · ${loan.termMonths} ay', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: tarimInk), maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: overdue ? const Color(0xFFFBE3E0) : tarimSoftRed, borderRadius: BorderRadius.circular(99)),
                child: Text(
                  overdue ? 'Gecikti' : '${loan.remainingInstallments} taksit',
                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: overdue ? const Color(0xFFB4453C) : tarimRed),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _TableRow(label: 'Kalan anapara', value: _tl(loan.outstandingPrincipalKurus), bold: true),
          _TableRow(label: 'Aylık taksit', value: _tl(loan.installmentKurus)),
          _TableRow(label: 'Sonraki ödeme', value: session.clock.shortDateForDayNumber(loan.nextDueDay)),
          const SizedBox(height: 8),
          SizedBox(
            height: 42,
            child: OutlinedButton(
              onPressed: onRepay,
              style: OutlinedButton.styleFrom(
                foregroundColor: tarimRed,
                side: const BorderSide(color: Color(0xFFBFD0B9)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                padding: EdgeInsets.zero,
              ),
              child: const Text('Krediyi Kapat', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      ),
    );
  }
}

class _NetWorthPainter extends CustomPainter {
  const _NetWorthPainter(this.values);
  final List<int> values;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final minV = values.reduce(math.min);
    final maxV = values.reduce(math.max);
    final span = (maxV - minV).abs();
    final padX = 8.0;
    final padTop = 12.0;
    final padBottom = 8.0;
    final usableW = size.width - padX * 2;
    final usableH = size.height - padTop - padBottom;
    final points = <Offset>[];
    for (var i = 0; i < values.length; i++) {
      final t = values.length == 1 ? 0.5 : i / (values.length - 1);
      final x = padX + usableW * t;
      final norm = span == 0 ? 0.55 : (values[i] - minV) / span;
      final y = padTop + usableH * (1 - norm);
      points.add(Offset(x, y));
    }

    // Alt dolgu
    final fill = Path()..moveTo(points.first.dx, size.height);
    for (final p in points) {
      fill.lineTo(p.dx, p.dy);
    }
    fill.lineTo(points.last.dx, size.height);
    fill.close();
    canvas.drawPath(fill, Paint()..color = tarimSoftRed.withValues(alpha: 0.75));

    // Çizgi
    final line = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      line.lineTo(points[i].dx, points[i].dy);
    }
    canvas.drawPath(
      line,
      Paint()
        ..color = tarimRed
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );

    // Son nokta altın
    canvas.drawCircle(points.last, 4.2, Paint()..color = const Color(0xFFE3B341));
    canvas.drawCircle(points.last, 2.0, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _NetWorthPainter oldDelegate) => oldDelegate.values != values;
}
