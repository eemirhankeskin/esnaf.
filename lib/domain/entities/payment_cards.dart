int _pi(Map<String, dynamic> j, String k, [int fallback = 0]) => (j[k] as num?)?.round() ?? fallback;

/// Banka kartı (debit) veya kredi kartı. Kart bilgileri oyuncuya özeldir.
class PaymentCard {
  PaymentCard({
    required this.id,
    required this.bankId,
    required this.type,
    required this.cardNumber,
    required this.holderName,
    required this.expiryMonth,
    required this.expiryYear,
    required this.cvv,
    required this.network,
    this.designKey = 'classic',
    this.status = 'active',
    this.creditLimitKurus = 0,
    this.availableLimitKurus = 0,
    this.debtKurus = 0,
    this.statementDebtKurus = 0,
    this.minPaymentKurus = 0,
    this.statementDay = 15,
    this.statementDueDay = 0,
    this.lastStatementDay = 0,
    this.openedDay = 0,
    this.annualInterestBps = 0,
  });

  final String id;
  final String bankId;

  /// `debit` veya `credit`.
  final String type;
  final String cardNumber;
  final String holderName;
  final int expiryMonth;
  final int expiryYear;
  final String cvv;
  final String network;
  final String designKey;

  /// `active`, `frozen` veya `cancelled`.
  String status;
  final int creditLimitKurus;
  int availableLimitKurus;
  int debtKurus;
  int statementDebtKurus;
  int minPaymentKurus;
  final int statementDay;
  int statementDueDay;
  int lastStatementDay;
  final int openedDay;
  final int annualInterestBps;

  bool get isCredit => type == 'credit';
  bool get isDebit => type == 'debit';
  bool get isActive => status == 'active';
  String get last4 => cardNumber.length >= 4 ? cardNumber.substring(cardNumber.length - 4) : cardNumber;
  String get formattedNumber {
    final buffer = StringBuffer();
    for (var i = 0; i < cardNumber.length; i++) {
      if (i > 0 && i % 4 == 0) buffer.write(' ');
      buffer.write(cardNumber[i]);
    }
    return buffer.toString();
  }

  String get expiryLabel => '${expiryMonth.toString().padLeft(2, '0')}/${expiryYear.toString().substring(2)}';
  String get typeLabel => isCredit ? 'Kredi Kartı' : 'Banka Kartı';

  Map<String, dynamic> toJson() => {
        'id': id,
        'bankId': bankId,
        'type': type,
        'cardNumber': cardNumber,
        'holderName': holderName,
        'expiryMonth': expiryMonth,
        'expiryYear': expiryYear,
        'cvv': cvv,
        'network': network,
        'designKey': designKey,
        'status': status,
        'creditLimitKurus': creditLimitKurus,
        'availableLimitKurus': availableLimitKurus,
        'debtKurus': debtKurus,
        'statementDebtKurus': statementDebtKurus,
        'minPaymentKurus': minPaymentKurus,
        'statementDay': statementDay,
        'statementDueDay': statementDueDay,
        'lastStatementDay': lastStatementDay,
        'openedDay': openedDay,
        'annualInterestBps': annualInterestBps,
      };

  factory PaymentCard.fromJson(Map<String, dynamic> j) => PaymentCard(
        id: j['id'] as String,
        bankId: j['bankId'] as String,
        type: j['type'] as String? ?? 'debit',
        cardNumber: j['cardNumber'] as String,
        holderName: j['holderName'] as String? ?? '',
        expiryMonth: _pi(j, 'expiryMonth', 1),
        expiryYear: _pi(j, 'expiryYear', 2030),
        cvv: j['cvv'] as String? ?? '000',
        network: j['network'] as String? ?? 'EsnafPay',
        designKey: j['designKey'] as String? ?? 'classic',
        status: j['status'] as String? ?? 'active',
        creditLimitKurus: _pi(j, 'creditLimitKurus'),
        availableLimitKurus: _pi(j, 'availableLimitKurus'),
        debtKurus: _pi(j, 'debtKurus'),
        statementDebtKurus: _pi(j, 'statementDebtKurus'),
        minPaymentKurus: _pi(j, 'minPaymentKurus'),
        statementDay: _pi(j, 'statementDay', 15),
        statementDueDay: _pi(j, 'statementDueDay'),
        lastStatementDay: _pi(j, 'lastStatementDay'),
        openedDay: _pi(j, 'openedDay'),
        annualInterestBps: _pi(j, 'annualInterestBps'),
      );
}
