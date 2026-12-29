import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/providers.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/content/content_models.dart';
import '../../domain/finance/bank_math.dart';
import '../../domain/finance/ledger.dart';
import '../shared/soft_widgets.dart';
import 'bank_style.dart';

Future<void> showBankDetailSheet(
  BuildContext context, {
  required String bankId,
  required ValueChanged<String> onOpenLoan,
  required ValueChanged<String> onOpenDeposit,
  required ValueChanged<String> onOpenTransfer,
  required void Function(String bankId, bool depositToBank) onOpenCash,
}) {
  return showSoftSheet<void>(
    context: context,
    builder: (_) => _BankDetailSheet(
      bankId: bankId,
      onOpenLoan: onOpenLoan,
      onOpenDeposit: onOpenDeposit,
      onOpenTransfer: onOpenTransfer,
      onOpenCash: onOpenCash,
    ),
  );
}

Future<void> showCashSheet(BuildContext context, {required String bankId, required bool depositToBank}) {
  return showSoftSheet<void>(context: context, builder: (_) => _CashSheet(bankId: bankId, depositToBank: depositToBank));
}

Future<void> showTransferSheet(BuildContext context, {required String fromBankId}) {
  return showSoftSheet<void>(context: context, builder: (_) => _TransferSheet(fromBankId: fromBankId));
}

class _BankDetailSheet extends ConsumerStatefulWidget {
  const _BankDetailSheet({
    required this.bankId,
    required this.onOpenLoan,
    required this.onOpenDeposit,
    required this.onOpenTransfer,
    required this.onOpenCash,
  });

  final String bankId;
  final ValueChanged<String> onOpenLoan;
  final ValueChanged<String> onOpenDeposit;
  final ValueChanged<String> onOpenTransfer;
  final void Function(String bankId, bool depositToBank) onOpenCash;

  @override
  ConsumerState<_BankDetailSheet> createState() => _BankDetailSheetState();
}

class _BankDetailSheetState extends ConsumerState<_BankDetailSheet> {
  bool _busy = false;

  void _closeAndOpen(VoidCallback open) {
    Navigator.of(context).pop();
    open();
  }

  Future<void> _openAccount() async {
    if (_busy) return;
    setState(() => _busy = true);
    final result = await ref.read(gameSessionProvider.notifier).openDemandAccount(widget.bankId);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!result.ok) await showMessageDialog(context, title: 'Hesap açılamadı', body: result.message);
  }

  Future<void> _applyPos(BankDef bank) async {
    if (_busy) return;
    setState(() => _busy = true);
    final result = await ref.read(gameSessionProvider.notifier).applyPos(widget.bankId);
    if (!mounted) return;
    setState(() => _busy = false);
    if (result.ok) {
      showAppSnack(context, result.message);
      Navigator.of(context).pop();
    } else {
      await showMessageDialog(context, title: 'POS başvurusu yapılamadı', body: result.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final content = session.content;
    final state = session.state;
    final bank = content.banksById[widget.bankId];
    if (bank == null) {
      return SoftSheetBody(
        title: 'Banka bulunamadı',
        child: SoftButton(label: 'Kapat', variant: SoftButtonVariant.secondary, onPressed: () => Navigator.of(context).pop(), expand: true),
      );
    }
    final hasAccount = state.banking.hasAccount(bank.id);
    final balance = state.banking.demandOf(bank.id);
    final rel = state.banking.relationships[bank.id];
    final level = BankMath.relationshipLevel(rel);
    final limit = BankMath.bankLoanLimit(state, content, bank);
    final loanRate = BankMath.loanRateBps(state, content, bank);
    final commission = BankMath.posCommissionBps(state, bank);
    final posActive = state.banking.posBankId == bank.id;
    final otherPos = state.banking.posBankId != null && !posActive;

    return SoftSheetBody(
      title: bank.name,
      subtitle: bank.description,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              BankLogo(bank: bank, size: 54),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(hasAccount ? 'Vadesiz hesap' : 'Vadesiz hesap açılmadı', style: AppText.label),
                    const SizedBox(height: 2),
                    Text(hasAccount ? formatMoney(balance, whole: true) : 'Ücretsiz açabilirsin', style: AppText.numberCard),
                  ],
                ),
              ),
              SoftPill(
                'Seviye $level / 5',
                background: bankColor(bank.primaryColorHex).withValues(alpha: 0.12),
                foreground: bankColor(bank.primaryColorHex),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text('İlişki puanı: ${rel?.points ?? 0} · Her 20 puanda bir seviye artar; faiz ve POS komisyonu indirimi kazandırır.', style: AppText.small),
          const SizedBox(height: 14),
          if (!hasAccount)
            SoftButton(
              label: 'Vadesiz Hesap Aç',
              icon: Icons.account_balance_wallet_outlined,
              busy: _busy,
              onPressed: _busy ? null : _openAccount,
              expand: true,
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                SoftButton(
                  label: 'Para Yatır',
                  icon: Icons.south_west_rounded,
                  dense: true,
                  variant: SoftButtonVariant.secondary,
                  onPressed: () => _closeAndOpen(() => widget.onOpenCash(bank.id, true)),
                ),
                SoftButton(
                  label: 'Para Çek',
                  icon: Icons.north_east_rounded,
                  dense: true,
                  variant: SoftButtonVariant.secondary,
                  onPressed: () => _closeAndOpen(() => widget.onOpenCash(bank.id, false)),
                ),
                SoftButton(
                  label: 'Transfer',
                  icon: Icons.swap_horiz_rounded,
                  dense: true,
                  variant: SoftButtonVariant.secondary,
                  onPressed: () => _closeAndOpen(() => widget.onOpenTransfer(bank.id)),
                ),
              ],
            ),
          const SizedBox(height: 20),

          // Kredi
          const Text('Kredi', style: AppText.cardTitle),
          const SizedBox(height: 8),
          SoftCard(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Column(
              children: [
                BankFactRow(label: 'Kredi notun', value: '${state.finance.creditScore} · ${BankMath.creditRatingLabel(state.finance.creditScore)}'),
                const SoftRowDivider(vertical: 0),
                BankFactRow(label: 'Asgari not şartı', value: '${bank.loanMinScore}'),
                const SoftRowDivider(vertical: 0),
                BankFactRow(label: 'Kredi limitin', value: formatMoney(limit, whole: true), valueColor: limit > 0 ? null : AppColors.danger),
                const SoftRowDivider(vertical: 0),
                BankFactRow(label: 'Güncel yıllık faiz', value: formatRateBps(loanRate)),
                if (bank.largeLoanThresholdKurus > 0) ...[
                  const SoftRowDivider(vertical: 0),
                  BankFactRow(
                    label: 'Büyük kredi eşiği',
                    value: '${formatMoney(bank.largeLoanThresholdKurus, whole: true)} · not ≥ ${bank.largeLoanMinScore}',
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          SoftButton(
            label: 'Kredi Başvurusu',
            icon: Icons.request_quote_outlined,
            dense: true,
            variant: SoftButtonVariant.secondary,
            onPressed: () => _closeAndOpen(() => widget.onOpenLoan(bank.id)),
            expand: true,
          ),
          const SizedBox(height: 20),

          // Mevduat
          const Text('Vadeli mevduat oranları', style: AppText.cardTitle),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final term in content.balance.depositTermsDays)
                SoftPill(
                  '$term gün · ${formatRateBps(BankMath.depositRateBps(state, content, bank, term))}',
                  background: AppColors.surfaceMuted,
                  foreground: AppColors.text,
                ),
            ],
          ),
          const SizedBox(height: 10),
          SoftButton(
            label: 'Vadeli Mevduat Aç',
            icon: Icons.savings_outlined,
            dense: true,
            variant: SoftButtonVariant.secondary,
            onPressed: () => _closeAndOpen(() => widget.onOpenDeposit(bank.id)),
            expand: true,
          ),
          const SizedBox(height: 20),

          // POS
          Row(
            children: [
              Expanded(child: Text('POS hizmeti', style: AppText.cardTitle)),
              if (posActive) const SoftPill.success('Aktif POS', icon: Icons.check_circle_outline_rounded, fontSize: 11),
            ],
          ),
          const SizedBox(height: 8),
          SoftCard(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Column(
              children: [
                BankFactRow(label: 'Komisyon oranı', value: formatRateBps(commission)),
                const SoftRowDivider(vertical: 0),
                BankFactRow(label: 'Hesaba geçiş', value: bank.posSettlementDays == 0 ? 'Aynı gün' : '${bank.posSettlementDays} gün sonra'),
                const SoftRowDivider(vertical: 0),
                BankFactRow(label: 'Aylık kullanım ücreti', value: bank.posMonthlyFeeKurus == 0 ? 'Ücretsiz' : formatMoney(bank.posMonthlyFeeKurus, whole: true)),
                const SoftRowDivider(vertical: 0),
                BankFactRow(label: 'İlişki komisyon indirimi', value: '${rel == null ? 0 : (rel.level * 5).clamp(0, 30)} baz puan'),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (!posActive)
            SoftButton(
              label: otherPos ? 'POS\'u Bu Bankaya Taşı' : 'POS Başvurusu Yap',
              icon: Icons.point_of_sale_rounded,
              dense: true,
              variant: SoftButtonVariant.secondary,
              busy: _busy,
              onPressed: _busy ? null : () => _applyPos(bank),
              expand: true,
            )
          else
            const Text('Kartlı satışlar bu bankanın POS\'u üzerinden tahsil edilir; net tutar yukarıdaki hesaba geçer.', style: AppText.small),
        ],
      ),
    );
  }
}

class _CashSheet extends ConsumerStatefulWidget {
  const _CashSheet({required this.bankId, required this.depositToBank});
  final String bankId;
  final bool depositToBank;

  @override
  ConsumerState<_CashSheet> createState() => _CashSheetState();
}

class _CashSheetState extends ConsumerState<_CashSheet> {
  late final TextEditingController _amountCtrl;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _amountCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final kurus = parseTlToKurus(_amountCtrl.text);
    if (kurus == null) {
      setState(() => _error = 'Geçerli bir tutar gir (ör. 5.000).');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final controller = ref.read(gameSessionProvider.notifier);
    final result = widget.depositToBank
        ? await controller.depositToDemand(widget.bankId, kurus)
        : await controller.withdrawFromDemand(widget.bankId, kurus);
    if (!mounted) return;
    if (result.ok) {
      showAppSnack(context, result.message);
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = false;
      _error = result.message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final bank = session.content.banksById[widget.bankId];
    if (bank == null) return const SizedBox.shrink();
    final available = widget.depositToBank ? LedgerMath.freeCash(session.state) : session.state.banking.demandOf(bank.id);
    final text = widget.depositToBank ? 'Serbest nakitten banka hesabına aktarılır; toplam nakdin değişmez.' : 'Banka hesabından serbest nakde aktarılır; toplam nakdin değişmez.';

    return SoftSheetBody(
      title: widget.depositToBank ? 'Vadesiz Hesaba Para Yatır' : 'Vadesizden Para Çek',
      subtitle: '${bank.name} · $text',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(child: Text('Kullanılabilir', style: AppText.label)),
              Text(formatMoney(available, whole: true), style: AppText.numberSmall),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _amountCtrl,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,₺ ]'))],
            style: AppText.numberCard.copyWith(fontSize: 22),
            decoration: InputDecoration(
              prefixText: '₺ ',
              prefixStyle: AppText.numberCard.copyWith(fontSize: 22, color: AppColors.primary),
              hintText: 'Örn: 5.000',
              errorText: _error,
              errorMaxLines: 3,
            ),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 14),
          SoftButton(
            label: widget.depositToBank ? 'Yatır' : 'Çek',
            icon: widget.depositToBank ? Icons.south_west_rounded : Icons.north_east_rounded,
            busy: _busy,
            onPressed: _busy ? null : _submit,
            expand: true,
          ),
        ],
      ),
    );
  }
}

class _TransferSheet extends ConsumerStatefulWidget {
  const _TransferSheet({required this.fromBankId});
  final String fromBankId;

  @override
  ConsumerState<_TransferSheet> createState() => _TransferSheetState();
}

class _TransferSheetState extends ConsumerState<_TransferSheet> {
  late final TextEditingController _amountCtrl;
  String? _toBankId;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _amountCtrl = TextEditingController();
    final session = ref.read(gameSessionProvider).valueOrNull;
    if (session != null) {
      _toBankId = session.state.banking.demandBalances.keys.firstWhere(
        (id) => id != widget.fromBankId && session.content.banksById.containsKey(id),
        orElse: () => '',
      );
      if (_toBankId!.isEmpty) _toBankId = null;
    }
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final toBankId = _toBankId;
    if (_busy || toBankId == null) return;
    final kurus = parseTlToKurus(_amountCtrl.text);
    if (kurus == null) {
      setState(() => _error = 'Geçerli bir tutar gir (ör. 5.000).');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref.read(gameSessionProvider.notifier).transferBetweenBanks(widget.fromBankId, toBankId, kurus);
    if (!mounted) return;
    if (result.ok) {
      showAppSnack(context, result.message);
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = false;
      _error = result.message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final content = session.content;
    final state = session.state;
    final fromBank = content.banksById[widget.fromBankId];
    if (fromBank == null) return const SizedBox.shrink();
    final fromBalance = state.banking.demandOf(fromBank.id);
    final targets = state.banking.demandBalances.keys
        .where((id) => id != fromBank.id && content.banksById.containsKey(id))
        .map((id) => content.banksById[id]!)
        .toList();
    final fee = fromBank.transferFeeKurus;
    final amount = parseTlToKurus(_amountCtrl.text) ?? 0;

    if (targets.isEmpty) {
      return SoftSheetBody(
        title: 'Bankalar Arası Transfer',
        subtitle: '${fromBank.name} hesabından diğer bankalara transfer.',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SoftCard(
              padding: EdgeInsets.all(16),
              child: SoftEmptyState(
                icon: Icons.account_balance_outlined,
                title: 'Başka bankada hesabın yok',
                body: 'Transfer yapabilmek için en az bir başka bankada vadesiz hesap açmalısın.',
              ),
            ),
            SoftButton(label: 'Kapat', variant: SoftButtonVariant.secondary, onPressed: () => Navigator.of(context).pop(), expand: true),
          ],
        ),
      );
    }
    final selectedTo = content.banksById[_toBankId] ?? targets.first;

    return SoftSheetBody(
      title: 'Bankalar Arası Transfer',
      subtitle: 'Para yalnızca banka değiştirir; toplam nakdin değişmez. Ücret gider yazılır.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SoftCard(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                BankLogo(bank: fromBank, size: 40),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Gönderen: ${fromBank.name}', style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 2),
                      Text('Vadesiz bakiye: ${formatMoney(fromBalance, whole: true)}', style: AppText.small),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Text('Alıcı banka', style: AppText.label),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final bank in targets)
                GestureDetector(
                  onTap: () => setState(() {
                    _toBankId = bank.id;
                    _error = null;
                  }),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.fromLTRB(8, 7, 12, 7),
                    decoration: BoxDecoration(
                      color: selectedTo.id == bank.id ? bankColor(bank.primaryColorHex).withValues(alpha: 0.10) : AppColors.surfaceMuted,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: selectedTo.id == bank.id ? bankColor(bank.primaryColorHex) : Colors.transparent, width: 1.4),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        BankLogo(bank: bank, size: 26),
                        const SizedBox(width: 6),
                        Text(bank.name, style: AppText.bodyStrong.copyWith(fontSize: 13)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _amountCtrl,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,₺ ]'))],
            style: AppText.numberCard.copyWith(fontSize: 22),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              prefixText: '₺ ',
              prefixStyle: AppText.numberCard.copyWith(fontSize: 22, color: AppColors.primary),
              hintText: 'Transfer tutarı (ör. 5.000)',
              errorText: _error,
              errorMaxLines: 3,
            ),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(color: AppColors.surfaceMuted, borderRadius: BorderRadius.circular(20)),
            child: Column(
              children: [
                BankFactRow(label: 'Transfer tutarı', value: formatMoney(amount, whole: true)),
                const SoftRowDivider(vertical: 0),
                BankFactRow(label: '${fromBank.name} işlem ücreti', value: formatMoney(fee, whole: true)),
                const SoftRowDivider(vertical: 0),
                BankFactRow(label: 'Kaynak hesaptan düşecek toplam', value: formatMoney(amount + fee, whole: true), valueColor: AppColors.primary),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SoftButton(
            label: 'Transferi Yap',
            icon: Icons.swap_horiz_rounded,
            busy: _busy,
            onPressed: _busy ? null : _submit,
            expand: true,
          ),
        ],
      ),
    );
  }
}
