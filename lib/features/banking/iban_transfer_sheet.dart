import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/content/content_models.dart';
import '../../domain/finance/iban_math.dart';
import '../../domain/finance/mail_payment.dart';
import '../shared/soft_widgets.dart';

Future<void> showIbanTransferSheet(
  BuildContext context, {
  required String bankId,
  PendingBankTransfer? prefill,
}) {
  return showSoftSheet<void>(
    context: context,
    builder: (_) => _IbanTransferSheet(bankId: bankId, prefill: prefill),
  );
}

class _IbanTransferSheet extends ConsumerStatefulWidget {
  const _IbanTransferSheet({required this.bankId, this.prefill});

  final String bankId;
  final PendingBankTransfer? prefill;

  @override
  ConsumerState<_IbanTransferSheet> createState() => _IbanTransferSheetState();
}

class _IbanTransferSheetState extends ConsumerState<_IbanTransferSheet> {
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _ibanCtrl = TextEditingController();
  final TextEditingController _amountCtrl = TextEditingController();
  String? _selectedNpcId;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final prefill = widget.prefill;
    if (prefill != null) {
      _selectedNpcId = prefill.recipientNpcId;
      _nameCtrl.text = prefill.recipientName;
      _ibanCtrl.text = IbanMath.format(prefill.recipientIban);
      _amountCtrl.text = editableTl(prefill.amountKurus);
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _ibanCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  void _pickRecipient(NpcDef npc) {
    setState(() {
      _selectedNpcId = npc.id;
      _nameCtrl.text = npc.name;
      _ibanCtrl.text = IbanMath.recipientIban(npc.id);
      _error = null;
    });
  }

  Future<void> _submit() async {
    if (_busy) return;
    final session = ref.read(gameSessionProvider).valueOrNull;
    if (session == null) return;
    final content = session.content;
    final bank = content.banksById[widget.bankId];
    if (bank == null) return;
    final name = _nameCtrl.text.trim();
    final iban = IbanMath.normalize(_ibanCtrl.text);
    final amount = parseTlToKurus(_amountCtrl.text);
    if (name.isEmpty) {
      setState(() => _error = 'Alıcı adını gir veya kayıtlı bir alıcı seç.');
      return;
    }
    if (!IbanMath.isValid(iban)) {
      setState(() => _error = 'Geçersiz IBAN. TR ile başlayan 26 karakterli bir IBAN gir.');
      return;
    }
    if (amount == null) {
      setState(() => _error = 'Geçerli bir tutar gir (ör. 5.000).');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref.read(gameSessionProvider.notifier).sendIbanTransfer(
          fromBankId: widget.bankId,
          recipientIban: iban,
          recipientName: name,
          amountKurus: amount,
          recipientNpcId: _selectedNpcId,
          paymentKind: widget.prefill?.paymentKind,
        );
    if (!mounted) return;
    setState(() => _busy = false);
    if (result.ok) {
      showAppSnack(context, result.message);
      Navigator.of(context).pop();
    } else {
      setState(() => _error = result.message);
      showAppSnack(context, result.message, error: true);
    }
  }

  String _infoFor(GameSession session, String? npcId, String rawIban) {
    final kind = widget.prefill?.paymentKind;
    if (kind != null) {
      switch (kind) {
        case 'rent':
          return 'Kira ödemesi: ödenmemiş kira borcundan düşülür, kalan kısım kira gideri yazılır.';
        case 'utilities':
          return 'Fatura ödemesi: ödenmemiş elektrik, su ve internet borcundan düşülür, kalan kısım gider yazılır.';
        case 'wages':
          return 'Maaş ödemesi: ödenmemiş maaş borcundan düşülür, kalan kısım personel gideri yazılır.';
        case 'bakery':
          return 'Fırın ödemesi: fırın borcundan düşülür; borç kapanınca teslimat yeniden başlar.';
        case 'other':
          return 'Diğer gider ödemesi: ödenmemiş diğer borçlardan düşülür, kalan kısım gider yazılır.';
      }
    }
    final npc = npcId == null ? null : session.content.npcsById[npcId];
    if (npc != null) {
      switch (npc.category) {
        case 'sirket':
          return 'Çalışan ödemesi: ödenmemiş maaş borcundan düşülür, kalan kısım personel gideri yazılır. İlişki ve sadakat artar.';
        case 'ticaret':
          return 'Tedarikçi ödemesi: işletme gideri yazılır; tedarikçiyle ilişki ve güven artar.';
        case 'emlak':
          return 'Mülk sahibi ödemesi: ödenmemiş kira borcundan düşülür, kalan kısım kira gideri yazılır.';
        default:
          return 'Kişisel transfer: sahibe ödeme sayılır ve özkaynaktan çıkar. İlişki ve güven artar.';
      }
    }
    final iban = IbanMath.normalize(rawIban);
    if (iban.isNotEmpty && IbanMath.isValid(iban)) {
      final ownBank = IbanMath.ownBankIdFromIban(iban);
      if (ownBank != null) {
        for (final bank in session.content.banks) {
          if (bank.id == ownBank) {
            if (IbanMath.ibanFor(seed: session.state.seed, bankId: ownBank) == iban) {
              return 'Kendi ${bank.name} hesabına transfer: bankalar arası transfer ücreti uygulanır ve karşı bankaya “para geldi” bildirimi düşer.';
            }
          }
        }
      }
    }
    return 'Tanınmayan IBAN’a gönderim sahibe ödeme (özkaynaktan çıkış) sayılır; kasa azalır, özkaynak düşer.';
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final content = session.content;
    final bank = content.banksById[widget.bankId];
    if (bank == null) return const SizedBox.shrink();
    final balance = session.state.banking.demandOf(widget.bankId);
    final quick = content.npcs.where((n) => const ['sirket', 'ticaret', 'emlak', 'aile', 'sosyal'].contains(n.category)).toList();
    final info = _infoFor(session, _selectedNpcId, _ibanCtrl.text);

    if (widget.prefill != null) {
      final prefill = widget.prefill!;
      return SoftSheetBody(
        title: 'Ödeme Gönder',
        subtitle: '${bank.name} vadesiz hesabından gönderim · Bakiye: ${formatMoney(balance, whole: true)}',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Ödeme bilgileri hazır. Onaylamak için Gönder’e bas.', style: AppText.small),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(color: AppColors.surfaceMuted, borderRadius: BorderRadius.circular(18)),
              child: Column(
                children: [
                  ValueRow(label: 'Alıcı', value: prefill.recipientName),
                  const SoftRowDivider(vertical: 0),
                  ValueRow(label: 'IBAN', value: IbanMath.format(prefill.recipientIban)),
                  if (prefill.label != null) ...[
                    const SoftRowDivider(vertical: 0),
                    ValueRow(label: 'Açıklama', value: prefill.label!),
                  ],
                  const SoftRowDivider(vertical: 0),
                  ValueRow(label: 'Tutar', value: formatMoney(prefill.amountKurus, whole: true), bold: true),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(color: const Color(0xFFF1F5FF), borderRadius: BorderRadius.circular(12)),
              child: Text(info, style: AppText.small.copyWith(color: AppColors.textSecondary, height: 1.35)),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: AppText.small.copyWith(color: AppColors.danger, fontWeight: FontWeight.w700)),
            ],
            const SizedBox(height: 14),
            SoftButton(
              key: const Key('iban_send_submit'),
              label: 'Gönder',
              icon: Icons.send_rounded,
              busy: _busy,
              onPressed: _busy ? null : _submit,
              expand: true,
            ),
            const SizedBox(height: 6),
            SoftButton(
              label: 'Vazgeç',
              variant: SoftButtonVariant.ghost,
              dense: true,
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
              expand: true,
            ),
          ],
        ),
      );
    }

    return SoftSheetBody(
      title: 'IBAN ile Para Gönder',
      subtitle: '${bank.name} vadesiz hesabından gönderim · Bakiye: ${formatMoney(balance, whole: true)}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Kayıtlı alıcılar', style: AppText.label),
          const SizedBox(height: 6),
          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: quick.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (context, index) {
                final npc = quick[index];
                final selected = npc.id == _selectedNpcId;
                return GestureDetector(
                  key: Key('iban_recipient_${npc.id}'),
                  onTap: () => _pickRecipient(npc),
                  child: Container(
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: selected ? AppColors.primary : Colors.white,
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: selected ? AppColors.primary : AppColors.divider),
                    ),
                    child: Text(
                      npc.name,
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: selected ? Colors.white : AppColors.text),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('iban_recipient_field'),
            controller: _nameCtrl,
            onChanged: (v) {
              final npc = _selectedNpcId == null ? null : content.npcsById[_selectedNpcId];
              if (npc != null && v.trim() != npc.name) _selectedNpcId = null;
              setState(() {});
            },
            decoration: const InputDecoration(hintText: 'Alıcı adı soyadı', labelText: 'Alıcı'),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('iban_field'),
            controller: _ibanCtrl,
            onChanged: (_) => setState(() {}),
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(hintText: 'TR__ ____ ____ ____ ____ ____ __', labelText: 'IBAN'),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('iban_amount_field'),
            controller: _amountCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(hintText: 'Ör. 5000', labelText: 'Tutar (₺)'),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(color: const Color(0xFFF1F5FF), borderRadius: BorderRadius.circular(12)),
            child: Text(info, style: AppText.small.copyWith(color: AppColors.textSecondary, height: 1.35)),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: AppText.small.copyWith(color: AppColors.danger, fontWeight: FontWeight.w700)),
          ],
          const SizedBox(height: 14),
          SoftButton(
            key: const Key('iban_send_submit'),
            label: 'Gönder',
            icon: Icons.send_rounded,
            busy: _busy,
            onPressed: _busy ? null : _submit,
            expand: true,
          ),
          const SizedBox(height: 6),
          SoftButton(
            label: 'Vazgeç',
            variant: SoftButtonVariant.ghost,
            dense: true,
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            expand: true,
          ),
        ],
      ),
    );
  }
}
