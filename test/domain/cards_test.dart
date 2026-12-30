import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/core/game_exception.dart';
import 'package:is_simulasyonu/domain/commands/banking_commands.dart';
import 'package:is_simulasyonu/domain/commands/card_commands.dart';
import 'package:is_simulasyonu/domain/content/content_models.dart';
import 'package:is_simulasyonu/domain/engine/new_game_factory.dart';
import 'package:is_simulasyonu/domain/entities/finance.dart';
import 'package:is_simulasyonu/domain/finance/card_math.dart';
import 'package:is_simulasyonu/domain/finance/ledger.dart';

import '../test_helpers.dart';

void main() {
  late GameContent content;
  setUpAll(() => content = loadTestContent());

  test('kart numarası Luhn uyumlu ve her oyuncuya özel üretilir', () {
    final bank = content.bank('bank_tarim');
    final a = CardMath.generate(
      id: 'card_1', seed: 42, sequence: 1, bank: bank, type: 'debit', holderName: 'Deniz', baseYear: 2026, openedDay: 1, creditScore: 1150,
    );
    final b = CardMath.generate(
      id: 'card_2', seed: 43, sequence: 1, bank: bank, type: 'debit', holderName: 'Deniz', baseYear: 2026, openedDay: 1, creditScore: 1150,
    );
    expect(a.cardNumber.length, 16);
    expect(_luhnOk(a.cardNumber), isTrue);
    expect(_luhnOk(b.cardNumber), isTrue);
    expect(a.cardNumber, isNot(b.cardNumber));
    expect(a.cvv, hasLength(3));
    expect(a.expiryMonth, inInclusiveRange(1, 12));
    expect(a.formattedNumber, contains(' '));
  });

  test('vadesiz hesap açmadan kart başvurusu yapılamaz; uyarı verir', () {
    final state = NewGameFactory.create(content: content, seed: 42, individualStart: true);
    expect(
      () => CardCommands.applyDebitCard(base: state, content: content, bankId: 'bank_tarim'),
      throwsA(isA<GameException>()),
    );
    expect(
      () => CardCommands.applyCreditCard(base: state, content: content, bankId: 'bank_tarim'),
      throwsA(isA<GameException>()),
    );
  });

  test('banka kartı ve kredi kartı ayrı; bilgiler, harcama, borç ödeme ve dondurma çalışır', () {
    var state = NewGameFactory.create(content: content, seed: 42, individualStart: true, legacyAllApps: true);
    state = BankingCommands.openDemandAccount(base: state, content: content, bankId: 'bank_tarim').state;
    // Test için banka hesabına nakit: kredi çekmeden sermaye ekle.
    final rich = state.deepCopy();
    rich.finance.accounts[Accounts.cash] = 50000000;
    rich.finance.accounts[Accounts.capital] = -50000000;
    state = BankingCommands.depositToDemand(base: rich, content: content, bankId: 'bank_tarim', amountKurus: 10000000).state;

    final debitOut = CardCommands.applyDebitCard(base: state, content: content, bankId: 'bank_tarim');
    state = debitOut.state;
    final debit = state.banking.cards.single;
    expect(debit.isDebit, isTrue);
    expect(debit.isCredit, isFalse);
    expect(debit.creditLimitKurus, 0);
    expect(debit.holderName, 'PATRON');

    final creditOut = CardCommands.applyCreditCard(base: state, content: content, bankId: 'bank_tarim');
    state = creditOut.state;
    final credit = state.banking.cards.firstWhere((c) => c.isCredit);
    expect(credit.isCredit, isTrue);
    expect(credit.cardNumber, isNot(debit.cardNumber));
    expect(credit.creditLimitKurus, greaterThan(0));
    expect(credit.availableLimitKurus, credit.creditLimitKurus);

    // Banka kartıyla harcama vadesiz hesaptan düşer.
    final beforeDemand = state.banking.demandOf('bank_tarim');
    final debitSpend = CardCommands.spendWithCard(
      base: state,
      content: content,
      cardId: debit.id,
      amountKurus: 500000,
      description: 'Market alışverişi',
      debitAccount: Accounts.other,
    ).state;
    expect(debitSpend.banking.demandOf('bank_tarim'), beforeDemand - 500000);
    expect(debitSpend.finance.balance(Accounts.creditCard), 0);
    expect(() => LedgerMath.assertBalanced(debitSpend), returnsNormally);

    // Kredi kartıyla harcama borca yazılır, limit düşer.
    final creditSpend = CardCommands.spendWithCard(
      base: debitSpend,
      content: content,
      cardId: credit.id,
      amountKurus: 1000000,
      description: 'Araç bakımı',
      debitAccount: Accounts.other,
    ).state;
    final used = creditSpend.banking.cards.firstWhere((c) => c.id == credit.id);
    expect(used.debtKurus, 1000000);
    expect(used.availableLimitKurus, credit.availableLimitKurus - 1000000);
    expect(creditSpend.finance.balance(Accounts.creditCard), -1000000);
    expect(() => LedgerMath.assertBalanced(creditSpend), returnsNormally);

    // Ödeme vadesiz hesaptan borcu azaltır.
    final paid = CardCommands.payCreditCard(base: creditSpend, content: content, cardId: credit.id, amountKurus: 400000).state;
    final afterPay = paid.banking.cards.firstWhere((c) => c.id == credit.id);
    expect(afterPay.debtKurus, 600000);
    expect(afterPay.availableLimitKurus, used.availableLimitKurus + 400000);
    expect(paid.finance.balance(Accounts.creditCard), -600000);
    expect(() => LedgerMath.assertBalanced(paid), returnsNormally);

    // Dondurulan kart kullanılamaz.
    final frozen = CardCommands.toggleFreeze(base: paid, content: content, cardId: credit.id).state;
    expect(frozen.banking.cards.firstWhere((c) => c.id == credit.id).status, 'frozen');
    expect(
      () => CardCommands.spendWithCard(
        base: frozen,
        content: content,
        cardId: credit.id,
        amountKurus: 1000,
        description: 'Test',
        debitAccount: Accounts.other,
      ),
      throwsA(isA<GameException>()),
    );
    // Borç varken iptal edilemez.
    expect(
      () => CardCommands.cancelCard(base: paid, content: content, cardId: credit.id),
      throwsA(isA<GameException>()),
    );
  });
}

bool _luhnOk(String digits) {
  var sum = 0;
  for (var i = 0; i < digits.length; i++) {
    var d = int.parse(digits[i]);
    if ((digits.length - 1 - i).isOdd) {
      d *= 2;
      if (d > 9) d -= 9;
    }
    sum += d;
  }
  return sum % 10 == 0;
}
