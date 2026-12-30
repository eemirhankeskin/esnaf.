import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/domain/commands/bank_commands.dart';
import 'package:is_simulasyonu/domain/commands/iban_commands.dart';
import 'package:is_simulasyonu/domain/entities/finance.dart';
import 'package:is_simulasyonu/domain/finance/iban_math.dart';
import 'package:is_simulasyonu/domain/finance/ledger.dart';
import 'package:is_simulasyonu/domain/finance/mail_payment.dart';

import '../test_helpers.dart';

void main() {
  final content = loadTestContent();

  test('mail ödeme bildirimi güncel borcu ve doğru alıcıyı döndürür', () {
    var state = runDays(content, newTestGame(content), 5).state;
    final rentMsg = state.inbox.firstWhere((m) => m.title == 'Ödeme yapılamadı: Kira ödemesi');
    final payment = mailPaymentFor(message: rentMsg, state: state, content: content);
    expect(payment, isNotNull);
    expect(payment!.kind, MailPaymentKind.rent);
    expect(payment.amountKurus, -state.finance.balance(Accounts.rentPayable));
    expect(payment.recipientNpcId, 'npc_emlak_hasan');
    expect(IbanMath.isValid(payment.recipientIban), isTrue);

    final normal = state.inbox.firstWhere((m) => m.title == 'Kuruluş kredisiyle başla');
    expect(mailPaymentFor(message: normal, state: state, content: content), isNull);
  });

  test('mailden banka seçilerek ödenen fatura borcu ve kasa dengelenir', () {
    var state = runDays(content, newTestGame(content), 5).state;
    final utilitiesMsg = state.inbox.firstWhere((m) => m.title == 'Ödeme yapılamadı: Fatura ödemesi');
    final payment = mailPaymentFor(message: utilitiesMsg, state: state, content: content)!;
    state = BankCommands.takeLoan(
      base: state,
      content: content,
      bankId: 'bank_emek',
      amountKurus: 10000000,
      termMonths: 12,
    ).state;
    final before = state.banking.demandOf('bank_emek');

    final out = IbanCommands.sendTransfer(
      base: state,
      content: content,
      fromBankId: 'bank_emek',
      recipientIban: payment.recipientIban,
      recipientName: payment.recipientName,
      amountKurus: payment.amountKurus,
      recipientNpcId: payment.recipientNpcId,
      paymentKind: payment.paymentKind,
    );
    final after = out.state;
    expect(after.finance.balance(Accounts.utilitiesPayable), 0);
    expect(after.banking.demandOf('bank_emek'), before - payment.amountKurus);
    expect(LedgerMath.netAssets(after), LedgerMath.totalEquity(after));
    expect(() => LedgerMath.assertBalanced(after), returnsNormally);
  });
}
