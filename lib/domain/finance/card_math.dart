import '../../core/game_random.dart';
import '../content/content_models.dart';
import '../entities/payment_cards.dart';

/// Oyuncuya özel Deterministik kart üretimi: numara (Luhn), CVV, son kullanma,
/// ağ ve tasarım her oyuncu/ kart için farklıdır.
abstract final class CardMath {
  static String luhnComplete(String first15) {
    var sum = 0;
    for (var i = 0; i < first15.length; i++) {
      var d = int.parse(first15[i]);
      if (i.isEven) {
        d *= 2;
        if (d > 9) d -= 9;
      }
      sum += d;
    }
    final check = (10 - (sum % 10)) % 10;
    return '$first15$check';
  }

  static String networkFor(BankDef bank) {
    switch (bank.logoKey) {
      case 'tarim':
        return 'TarımPay';
      case 'netpara':
        return 'NetPay';
      case 'emek':
        return 'EmekPay';
      default:
        return 'EsnafPay';
    }
  }

  static PaymentCard generate({
    required String id,
    required int seed,
    required int sequence,
    required BankDef bank,
    required String type,
    required String holderName,
    required int baseYear,
    required int openedDay,
    required int creditScore,
  }) {
    final rng = GameRandom(deriveSeed(seed, sequence, RngStreams.cards));
    final prefix = switch (bank.logoKey) {
      'tarim' => 4,
      'netpara' => 5,
      'emek' => 6,
      _ => 4,
    };
    final first15 = StringBuffer();
    first15.write(prefix);
    for (var i = 1; i < 15; i++) {
      first15.write(rng.range(0, 10));
    }
    final number = luhnComplete(first15.toString());
    final month = 1 + rng.range(0, 12);
    final year = baseYear + 3 + rng.range(0, 4);
    final cvv = (100 + rng.range(0, 900)).toString();
    final design = '${bank.logoKey}_${type}_${sequence % 3}';
    final isCredit = type == 'credit';
    final limit = isCredit ? creditLimitKurus(creditScore, bank) : 0;
    final annualRate = isCredit ? 2400 + bank.loanSpreadBps : 0;
    final name = holderName.trim().isEmpty ? 'PATRON' : holderName.trim().toUpperCase();
    return PaymentCard(
      id: id,
      bankId: bank.id,
      type: type,
      cardNumber: number,
      holderName: name,
      expiryMonth: month,
      expiryYear: year,
      cvv: cvv,
      network: networkFor(bank),
      designKey: design,
      creditLimitKurus: limit,
      availableLimitKurus: limit,
      statementDay: 15,
      openedDay: openedDay,
      annualInterestBps: annualRate,
    );
  }

  static int creditLimitKurus(int creditScore, BankDef bank) {
    final raw = (2500000 + creditScore.clamp(0, 1900) * 2000) * bank.loanLimitMultiplierBps ~/ 10000;
    return (raw ~/ 100000) * 100000;
  }
}
