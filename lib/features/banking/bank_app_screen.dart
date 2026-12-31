import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/entities/finance.dart';
import '../../domain/finance/bank_math.dart';
import '../../domain/finance/iban_math.dart';
import '../../domain/finance/ledger.dart';
import '../../domain/finance/mail_payment.dart';
import '../finance/bank_sheets.dart';
import '../finance/banking_sheets.dart';
import '../finance/banking_tab.dart';
import '../shared/soft_widgets.dart';
import 'bank_cards_section.dart';
import 'iban_transfer_sheet.dart';

Color _hexColor(String hex) {
  final cleaned = hex.replaceAll('#', '');
  final value = int.tryParse(cleaned, radix: 16);
  return value == null ? AppColors.primary : Color(0xFF000000 | value);
}

/// Üç bankadan birinin kendi temalı mobil bankacılık uygulaması.
/// Hesap, IBAN ile para gönderme, kredi, mevduat, POS ve hesap hareketleri.
class BankAppScreen extends ConsumerStatefulWidget {
  const BankAppScreen({super.key, required this.session, required this.bankId, this.initialTransfer});

  final GameSession session;
  final String bankId;
  final PendingBankTransfer? initialTransfer;

  @override
  ConsumerState<BankAppScreen> createState() => _BankAppScreenState();
}

class _BankAppScreenState extends ConsumerState<BankAppScreen> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    final transfer = widget.initialTransfer;
    if (transfer != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        showIbanTransferSheet(context, bankId: widget.bankId, prefill: transfer);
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
    final result = await ref.read(gameSessionProvider.notifier).applyPos(widget.bankId);
    if (!mounted) return;
    showAppSnack(context, result.message, error: !result.ok);
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull ?? widget.session;
    final content = session.content;
    final state = session.state;
    final bank = content.banksById[widget.bankId];
    if (bank == null) {
      return const Center(child: Text('Banka bulunamadı.', style: AppText.meta));
    }
    final primary = _hexColor(bank.primaryColorHex);
    final accent = _hexColor(bank.secondaryColorHex);
    final hasAccount = state.banking.hasAccount(bank.id);
    final balance = state.banking.demandOf(bank.id);
    final iban = IbanMath.ibanFor(seed: state.seed, bankId: bank.id);
    final light = Color.lerp(primary, Colors.white, 0.92)!;

    return ColoredBox(
      color: light,
      child: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            child: Row(
              children: [
                for (var i = 0; i < 5; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1.5),
                      child: GestureDetector(
                        key: Key('bank_tab_$i'),
                        onTap: () => setState(() => _tab = i),
                        child: Container(
                          height: 36,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _tab == i ? primary : primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              const ['Hesap', 'Kredi', 'Mevduat', 'POS', 'Kartlar'][i],
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: _tab == i ? Colors.white : primary),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 26),
              children: [
                if (_tab == 0) ..._accountTab(session, bank.id, bank.name, primary, accent, light, hasAccount, balance, iban),
                if (_tab == 1) ..._loanTab(session, bank.id, bank.name, primary, accent),
                if (_tab == 2) ..._depositTab(session, bank.id, primary, accent),
                if (_tab == 3) ..._posTab(session, bank.id, bank.name, primary, accent),
                if (_tab == 4) BankCardsSection(bankId: bank.id, primary: primary, accent: accent),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _accountTab(
    GameSession session,
    String bankId,
    String bankName,
    Color primary,
    Color accent,
    Color light,
    bool hasAccount,
    int balance,
    String iban,
  ) {
    final state = session.state;
    final fin = state.finance;
    final netAssets = LedgerMath.netAssets(state);
    final totalAssets = LedgerMath.totalAssets(state);
    final totalLiabilities = LedgerMath.totalLiabilities(state);
    final rel = state.banking.relationships[bankId];

    return [
      // Şirket özeti
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(child: _OverviewCell(label: 'Net varlık', value: formatMoney(netAssets, whole: true))),
                Expanded(child: _OverviewCell(label: 'Bu bankadaki', value: hasAccount ? formatMoney(balance, whole: true) : '—')),
                Expanded(child: _OverviewCell(label: 'Kredi notu', value: '${fin.creditScore}')),
              ],
            ),
            const SizedBox(height: 8),
            // Net varlık kırılımı: vadesiz hesaptaki para varlıklar içinde yer alır.
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(color: light, borderRadius: BorderRadius.circular(9)),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'Varlıklar ${formatMoney(totalAssets, whole: true)} · Borçlar ${formatMoney(totalLiabilities, whole: true)}',
                  key: Key('bank_net_breakdown_$bankId'),
                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: primary),
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      const Padding(
        padding: EdgeInsets.only(left: 4, bottom: 6),
        child: Text('Hesaplar', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.textSecondary)),
      ),
      // Hesap kartı
      Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [primary, Color.lerp(primary, accent, 0.55)!]),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [BoxShadow(color: primary.withValues(alpha: 0.28), blurRadius: 16, offset: const Offset(0, 8))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(11)),
                  child: const Icon(Icons.account_balance_rounded, size: 18, color: Colors.white),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(bankName, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis),
                      Text(
                        hasAccount ? 'Vadesiz hesap · İlişki seviyesi ${rel?.level ?? 0}/5' : 'Vadesiz hesap açılmadı',
                        style: const TextStyle(fontSize: 10.5, color: Colors.white70, fontWeight: FontWeight.w600),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                if (hasAccount)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(99)),
                    child: const Text('Aktif', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white)),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Text('$bankName vadesiz hesabı', style: const TextStyle(fontSize: 11, color: Colors.white70, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(hasAccount ? formatMoney(balance, whole: true) : '—', style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w800, color: Colors.white, height: 1.05)),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(10)),
              child: Row(
                children: [
                  const Text('IBAN', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white70, letterSpacing: 0.5)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        hasAccount ? IbanMath.format(iban) : 'Hesap açınca oluşturulur',
                        key: Key('bank_iban_$bankId'),
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: hasAccount ? Colors.white : Colors.white70, letterSpacing: 0.4),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (!hasAccount) ...[
              const SizedBox(height: 12),
              SizedBox(
                height: 40,
                child: FilledButton.icon(
                  key: Key('bank_open_account_button_$bankId'),
                  onPressed: () async {
                    final result = await ref.read(gameSessionProvider.notifier).openDemandAccount(bankId);
                    if (!mounted) return;
                    showAppSnack(context, result.message, error: !result.ok);
                  },
                  icon: const Icon(Icons.add_card_rounded, size: 17),
                  label: const Text('Vadesiz Hesap Aç', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                  style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: primary, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                ),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 12),
      // Hızlı işlemler
      Row(
        children: [
          Expanded(
            child: _ActionButton(
              key: Key('bank_send_button_$bankId'),
              icon: Icons.send_rounded,
              label: 'Para Gönder',
              filled: true,
              color: primary,
              onTap: hasAccount ? () => showIbanTransferSheet(context, bankId: bankId) : null,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _ActionButton(
              key: Key('bank_own_transfer_button_$bankId'),
              icon: Icons.swap_horiz_rounded,
              label: 'Transfer',
              color: primary,
              onTap: hasAccount ? () => showTransferSheet(context, fromBankId: bankId) : null,
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: _ActionButton(
              key: Key('bank_deposit_cash_button_$bankId'),
              icon: Icons.add_circle_outline_rounded,
              label: 'Para Yatır',
              color: primary,
              onTap: hasAccount ? () => showCashSheet(context, bankId: bankId, depositToBank: true) : null,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _ActionButton(
              key: Key('bank_withdraw_cash_button_$bankId'),
              icon: Icons.remove_circle_outline_rounded,
              label: 'Para Çek',
              color: primary,
              onTap: hasAccount ? () => showCashSheet(context, bankId: bankId, depositToBank: false) : null,
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: _ActionButton(
              key: const Key('bank_quick_loan_button'),
              icon: Icons.request_quote_outlined,
              label: 'Kredi Al',
              color: primary,
              onTap: () => showLoanSheet(context, bankId: bankId),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _ActionButton(
              key: const Key('bank_quick_deposit_button'),
              icon: Icons.savings_outlined,
              label: 'Mevduat Aç',
              color: primary,
              onTap: () => showDepositSheet(context, bankId: bankId),
            ),
          ),
        ],
      ),
      const SizedBox(height: 16),
      // Hesap hareketleri
      Row(
        children: [
          const Expanded(child: Text('Hesap Hareketleri', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.textSecondary))),
          Text(bankName, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: primary)),
        ],
      ),
      const SizedBox(height: 8),
      ..._transactions(session, bankId, bankName, primary),
      const SizedBox(height: 8),
      Text(session.content.banksById[bankId]?.description ?? '', style: AppText.small.copyWith(height: 1.4)),
    ];
  }

  List<Widget> _transactions(GameSession session, String bankId, String bankName, Color primary) {
    final txList = session.state.finance.recentTransactions
        .where((tx) => tx.relatedId == bankId || tx.description.contains(bankName))
        .take(8)
        .toList();
    if (txList.isEmpty) {
      return [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
          child: const Center(child: Text('Bu hesapta henüz hareket yok. Para yatırma, transfer veya ödeme yaptığında burada görünür.', style: AppText.small, textAlign: TextAlign.center)),
        ),
      ];
    }
    return [
      Container(
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
        child: Column(
          children: [
            for (var i = 0; i < txList.length; i++) ...[
              if (i > 0) const Divider(height: 1, indent: 14, color: AppColors.divider),
              Builder(builder: (context) {
                final tx = txList[i];
                final delta = tx.cashDeltaKurus;
                final outgoing = delta < 0;
                final amountText = delta == 0 ? formatMoney(tx.amountKurus, whole: true) : (outgoing ? '-${formatMoney(-delta, whole: true)}' : '+${formatMoney(delta, whole: true)}');
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(color: primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                        child: Icon(outgoing ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded, size: 16, color: primary),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(tx.description, style: AppText.small.copyWith(fontWeight: FontWeight.w700, color: AppColors.text), maxLines: 1, overflow: TextOverflow.ellipsis),
                            Text(session.clock.shortDateForDayNumber(tx.day == 0 ? 1 : tx.day), style: AppText.small.copyWith(color: AppColors.textMuted)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(amountText, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: outgoing ? AppColors.danger : const Color(0xFF1C8F62))),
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

  List<Widget> _loanTab(GameSession session, String bankId, String bankName, Color primary, Color accent) {
    final state = session.state;
    final content = session.content;
    final bank = content.banksById[bankId]!;
    final limit = BankMath.bankLoanLimit(state, content, bank);
    final ownLoans = state.finance.loans.where((l) => l.bankId == bankId).toList();
    return [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [primary, Color.lerp(primary, accent, 0.5)!]),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Kredi notun', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Colors.white70)),
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('${state.finance.creditScore}', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: Colors.white, height: 1)),
                const Padding(padding: EdgeInsets.only(left: 5, bottom: 3), child: Text('/ 1900', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white70))),
              ],
            ),
            const SizedBox(height: 8),
            Text('${bank.name} kullanılabilir kredi limiti: ${formatMoney(limit, whole: true)}', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Colors.white)),
          ],
        ),
      ),
      const SizedBox(height: 12),
      SizedBox(
        height: 46,
        child: FilledButton.icon(
          key: const Key('bank_loan_apply_button'),
          onPressed: () => showLoanSheet(context, bankId: bankId),
          icon: const Icon(Icons.account_balance_wallet_outlined, size: 18),
          label: const Text('Kredi Al', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
          style: FilledButton.styleFrom(backgroundColor: primary, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))),
        ),
      ),
      const SizedBox(height: 14),
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: Text('${bank.name} kredileri', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.textSecondary)),
      ),
      if (ownLoans.isEmpty)
        Container(
          padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
          child: const Center(child: Text('Bu bankada aktif kredin yok.', style: AppText.small)),
        )
      else
        for (final loan in ownLoans) ...[
          LoanPositionCard(loan: loan, session: session, onRepay: () => _repay(loan)),
          const SizedBox(height: 10),
        ],
    ];
  }

  List<Widget> _depositTab(GameSession session, String bankId, Color primary, Color accent) {
    final state = session.state;
    final content = session.content;
    final bank = content.banksById[bankId]!;
    final ownDeposits = state.finance.deposits.where((d) => d.bankId == bankId).toList();
    final otherDeposits = state.finance.deposits.where((d) => d.bankId != bankId).toList();
    final terms = content.balance.depositTermsDays.take(3).toList();
    return [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [primary, Color.lerp(primary, accent, 0.5)!]),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Vadeli mevduat', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Colors.white)),
            const SizedBox(height: 4),
            const Text('Vade sonunda anapara ve faiz bu bankadaki vadesiz hesabına döner.', style: TextStyle(fontSize: 11.5, color: Colors.white70, height: 1.35)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final term in terms)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(99)),
                    child: Text('$term gün · ${formatRateBps(BankMath.depositRateBps(state, content, bank, term))}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white)),
                  ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      SizedBox(
        height: 46,
        child: FilledButton.icon(
          key: const Key('bank_deposit_open_button'),
          onPressed: () => showDepositSheet(context, bankId: bankId),
          icon: const Icon(Icons.savings_outlined, size: 18),
          label: const Text('Mevduat Aç', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
          style: FilledButton.styleFrom(backgroundColor: primary, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))),
        ),
      ),
      const SizedBox(height: 14),
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: Text('${bank.name} mevduatları', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.textSecondary)),
      ),
      if (ownDeposits.isEmpty)
        Container(
          padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
          child: const Center(child: Text('Bu bankada vadeli mevduatın yok.', style: AppText.small)),
        )
      else
        for (final deposit in ownDeposits) ...[
          DepositPositionCard(deposit: deposit, session: session, onWithdraw: () => _withdraw(deposit)),
          const SizedBox(height: 10),
        ],
      if (otherDeposits.isNotEmpty) ...[
        const Padding(
          padding: EdgeInsets.only(left: 4, top: 4, bottom: 8),
          child: Text('Diğer bankalardaki mevduatlarım', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.textSecondary)),
        ),
        for (final deposit in otherDeposits) ...[
          DepositPositionCard(deposit: deposit, session: session, onWithdraw: () => _withdraw(deposit)),
          const SizedBox(height: 10),
        ],
      ],
    ];
  }

  List<Widget> _posTab(GameSession session, String bankId, String bankName, Color primary, Color accent) {
    final state = session.state;
    final content = session.content;
    final bank = content.banksById[bankId]!;
    final active = state.banking.posBankId == bankId;
    final otherActive = state.banking.posBankId != null && !active;
    final commission = BankMath.posCommissionBps(state, bank);
    return [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: primary.withValues(alpha: 0.25))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
                  child: Icon(Icons.point_of_sale_rounded, size: 21, color: primary),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('$bankName POS', style: AppText.bodyStrong),
                      Text(active ? 'POS hizmetin bu bankada aktif.' : 'Kartlı satışlar için POS başvurusu.', style: AppText.small),
                    ],
                  ),
                ),
                if (active) const SoftPill.success('Aktif'),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: primary.withValues(alpha: 0.06), borderRadius: BorderRadius.circular(12)),
              child: Column(
                children: [
                  _FactRow(label: 'Kart komisyonu', value: formatRateBps(commission)),
                  _FactRow(label: 'Aylık POS ücreti', value: bank.posMonthlyFeeKurus == 0 ? 'Yok' : formatMoney(bank.posMonthlyFeeKurus, whole: true)),
                  _FactRow(label: 'Hesaba geçiş', value: bank.posSettlementDays == 0 ? 'Aynı gün' : '${bank.posSettlementDays} gün sonra'),
                  _FactRow(label: 'Üye işyeri', value: state.store.name, last: true),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      if (active)
        Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 14),
          decoration: BoxDecoration(color: primary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
          child: const Center(child: Text('Kartlı satış gelirleri bu bankanın vadesiz hesabına aktarılır.', style: AppText.small, textAlign: TextAlign.center)),
        )
      else
        SizedBox(
          height: 46,
          child: FilledButton.icon(
            key: const Key('bank_pos_apply_button'),
            onPressed: _applyPos,
            icon: const Icon(Icons.point_of_sale_rounded, size: 18),
            label: Text(otherActive ? 'POS’u Bu Bankaya Taşı' : 'POS Başvurusu Yap', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
            style: FilledButton.styleFrom(backgroundColor: primary, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))),
          ),
        ),
      if (otherActive) ...[
        const SizedBox(height: 10),
        Text(
          'Şu an POS hizmetin ${content.bankName(state.banking.posBankId!)} üzerinden yürüyor. Buradan başvurursan POS bu bankaya taşınır.',
          style: AppText.small,
        ),
      ],
    ];
  }
}

class _OverviewCell extends StatelessWidget {
  const _OverviewCell({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
        const SizedBox(height: 2),
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: AppText.numberSmall.copyWith(fontSize: 13))),
      ],
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    this.filled = false,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final bg = filled ? (enabled ? color : color.withValues(alpha: 0.4)) : Colors.white;
    final fg = filled ? Colors.white : (enabled ? color : AppColors.textMuted);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(13),
          border: filled ? null : Border.all(color: enabled ? color.withValues(alpha: 0.28) : AppColors.divider),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: fg),
            const SizedBox(width: 7),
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

class _FactRow extends StatelessWidget {
  const _FactRow({required this.label, required this.value, this.last = false});
  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 7),
      child: Row(
        children: [
          Expanded(child: Text(label, style: AppText.small)),
          Text(value, style: AppText.small.copyWith(fontWeight: FontWeight.w800, color: AppColors.text)),
        ],
      ),
    );
  }
}
