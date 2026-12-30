import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/core/game_exception.dart';
import 'package:is_simulasyonu/domain/commands/banking_commands.dart';
import 'package:is_simulasyonu/domain/commands/iban_commands.dart';
import 'package:is_simulasyonu/domain/entities/finance.dart';
import 'package:is_simulasyonu/domain/finance/iban_math.dart';
import 'package:is_simulasyonu/domain/finance/ledger.dart';

import '../test_helpers.dart';

void main() {
  late final content = loadTestContent();

  test('IBAN üretimi deterministik ve doğrulanabilir', () {
    final a = IbanMath.ibanFor(seed: 42, bankId: 'bank_tarim');
    expect(a, IbanMath.ibanFor(seed: 42, bankId: 'bank_tarim'));
    expect(a.length, 26);
    expect(a.startsWith('TR'), isTrue);
    expect(IbanMath.isValid(a), isTrue);
    expect(IbanMath.ownBankIdFromIban(a), 'bank_tarim');
    final n = IbanMath.ibanFor(seed: 42, bankId: 'bank_netpara');
    expect(n, isNot(a));
    expect(IbanMath.ownBankIdFromIban(n), 'bank_netpara');
    expect(IbanMath.isValid(n), isTrue);
    final rec = IbanMath.recipientIban('npc_ayse');
    expect(IbanMath.isValid(rec), isTrue);
    expect(IbanMath.isValid('TR000000000000000000000000'), isFalse);
    expect(IbanMath.isValid('DE123'), isFalse);
  });

  test('tanınmayan IBAN’a gönderim özkaynaktan çıkar ve bildirim üretir', () {
    var state = fundedTestGame(content);
    state = BankingCommands.openDemandAccount(base: state, content: content, bankId: 'bank_tarim').state;
    state = BankingCommands.depositToDemand(base: state, content: content, bankId: 'bank_tarim', amountKurus: 10000000).state;
    final iban = IbanMath.recipientIban('ahmet_yilmaz');

    final out = IbanCommands.sendTransfer(
      base: state,
      content: content,
      fromBankId: 'bank_tarim',
      recipientIban: iban,
      recipientName: 'Ahmet Yılmaz',
      amountKurus: 500000,
    );
    final s = out.state;
    LedgerMath.assertBalanced(s);
    expect(s.banking.demandOf('bank_tarim'), 9500000);
    expect(s.finance.balance(Accounts.drawings), 500000);
    expect(LedgerMath.drawings(s), 500000);
    expect(s.finance.balance(Accounts.cash), 14500000);
    expect(LedgerMath.totalEquity(s), LedgerMath.netAssets(s));
    expect(out.journal.single.type, 'owner_drawing');
    expect(s.phone.notifications, hasLength(1));
    expect(s.phone.notifications.first.appId, 'bank_tarim');
    expect(s.phone.notifications.first.body, contains('Ahmet Yılmaz'));
    expect(s.phone.notifications.first.body, contains('5.000'));
  });

  test('çalışan, tedarikçi ve mülk sahibi ödemeleri ilgili gider/borç hesabına yazılır', () {
    var state = fundedTestGame(content);
    state = BankingCommands.openDemandAccount(base: state, content: content, bankId: 'bank_tarim').state;
    state = BankingCommands.depositToDemand(base: state, content: content, bankId: 'bank_tarim', amountKurus: 12000000).state;

    final employeeOut = IbanCommands.sendTransfer(
      base: state,
      content: content,
      fromBankId: 'bank_tarim',
      recipientIban: IbanMath.recipientIban('npc_ayse'),
      recipientName: 'Ayşe Kaya',
      amountKurus: 200000,
      recipientNpcId: 'npc_ayse',
    );
    final afterEmployee = employeeOut.state;
    LedgerMath.assertBalanced(afterEmployee);
    expect(afterEmployee.finance.balance(Accounts.salary), 200000);
    expect(afterEmployee.finance.balance(Accounts.drawings), 0);
    final ayse = afterEmployee.social.npcs['npc_ayse']!;
    expect(ayse.relationship, greaterThan(50));
    expect(ayse.memories.any((m) => m.text.contains('ödeme aldı')), isTrue);

    final supplierOut = IbanCommands.sendTransfer(
      base: afterEmployee,
      content: content,
      fromBankId: 'bank_tarim',
      recipientIban: IbanMath.recipientIban('npc_supplier_anadolu'),
      recipientName: 'Anadolu Toptan Temsilcisi',
      amountKurus: 150000,
      recipientNpcId: 'npc_supplier_anadolu',
    );
    final afterSupplier = supplierOut.state;
    LedgerMath.assertBalanced(afterSupplier);
    expect(afterSupplier.finance.balance(Accounts.other), 150000);
    expect(afterSupplier.social.npcs['npc_supplier_anadolu']!.loyalty, greaterThan(50));

    final landlordOut = IbanCommands.sendTransfer(
      base: afterSupplier,
      content: content,
      fromBankId: 'bank_tarim',
      recipientIban: IbanMath.recipientIban('npc_emlak_nuri'),
      recipientName: 'Nuri Bey',
      amountKurus: 100000,
      recipientNpcId: 'npc_emlak_nuri',
    );
    final afterLandlord = landlordOut.state;
    LedgerMath.assertBalanced(afterLandlord);
    expect(afterLandlord.finance.balance(Accounts.rent), 100000);
    expect(afterLandlord.phone.notifications.length, 3);
  });

  test('kendi diğer banka hesabına IBAN transferi “para geldi” bildirimi üretir', () {
    var state = fundedTestGame(content);
    state = BankingCommands.openDemandAccount(base: state, content: content, bankId: 'bank_tarim').state;
    state = BankingCommands.depositToDemand(base: state, content: content, bankId: 'bank_tarim', amountKurus: 10000000).state;
    state = BankingCommands.openDemandAccount(base: state, content: content, bankId: 'bank_netpara').state;
    final targetIban = IbanMath.ibanFor(seed: state.seed, bankId: 'bank_netpara');

    final out = IbanCommands.sendTransfer(
      base: state,
      content: content,
      fromBankId: 'bank_tarim',
      recipientIban: targetIban,
      recipientName: 'NetPara hesabım',
      amountKurus: 1000000,
    );
    final s = out.state;
    LedgerMath.assertBalanced(s);
    expect(s.banking.demandOf('bank_netpara'), 1000000);
    expect(s.banking.demandOf('bank_tarim'), 10000000 - 1000000 - 500);
    expect(s.finance.balance(Accounts.bankFees), 500);
    expect(s.phone.notifications.any((n) => n.appId == 'bank_netpara' && n.body.contains('hesabına geldi')), isTrue);
    expect(s.phone.notifications.any((n) => n.appId == 'bank_tarim' && n.body.contains('gönderildi')), isTrue);
  });

  test('geçersiz IBAN ve yetersiz bakiye reddedilir', () {
    var state = fundedTestGame(content);
    state = BankingCommands.openDemandAccount(base: state, content: content, bankId: 'bank_tarim').state;
    expect(
      () => IbanCommands.sendTransfer(
        base: state,
        content: content,
        fromBankId: 'bank_tarim',
        recipientIban: 'TR123',
        recipientName: 'Test',
        amountKurus: 1000,
      ),
      throwsA(isA<GameException>()),
    );
    expect(
      () => IbanCommands.sendTransfer(
        base: state,
        content: content,
        fromBankId: 'bank_tarim',
        recipientIban: IbanMath.recipientIban('x'),
        recipientName: 'Test',
        amountKurus: 1000,
      ),
      throwsA(isA<GameException>()),
    );
  });
}
