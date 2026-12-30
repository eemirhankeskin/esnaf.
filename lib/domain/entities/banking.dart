import 'payment_cards.dart';

int _i(Map<String, dynamic> j, String k, [int fallback = 0]) => (j[k] as num?)?.round() ?? fallback;

/// Banka ile müşteri ilişkisi; genel kredi notundan ayrıdır.
class BankRelationship {
  BankRelationship({
    required this.bankId,
    this.points = 0,
    this.totalLoansTaken = 0,
    this.onTimePayments = 0,
    this.latePayments = 0,
    this.depositOpenings = 0,
    this.posApplications = 0,
    this.transfers = 0,
  });

  String bankId;

  /// İlişki puanı; her 20 puanda bir seviye (0–5) artar.
  int points;
  int totalLoansTaken;
  int onTimePayments;
  int latePayments;
  int depositOpenings;
  int posApplications;
  int transfers;

  int get level => (points ~/ 20).clamp(0, 5);

  Map<String, dynamic> toJson() => {
        'bankId': bankId,
        'points': points,
        'totalLoansTaken': totalLoansTaken,
        'onTimePayments': onTimePayments,
        'latePayments': latePayments,
        'depositOpenings': depositOpenings,
        'posApplications': posApplications,
        'transfers': transfers,
      };

  factory BankRelationship.fromJson(Map<String, dynamic> j) => BankRelationship(
        bankId: j['bankId'] as String,
        points: _i(j, 'points'),
        totalLoansTaken: _i(j, 'totalLoansTaken'),
        onTimePayments: _i(j, 'onTimePayments'),
        latePayments: _i(j, 'latePayments'),
        depositOpenings: _i(j, 'depositOpenings'),
        posApplications: _i(j, 'posApplications'),
        transfers: _i(j, 'transfers'),
      );
}

/// POS ile yapılan kartlı satışın bankaya geçecek net tahsilatını temsil eder.
/// Muhasebede `asset.posReceivable` hesabı, bekleyen bu tutarların toplamına eşittir.
class CardSettlement {
  CardSettlement({
    required this.id,
    required this.bankId,
    required this.grossKurus,
    required this.commissionKurus,
    required this.netKurus,
    required this.saleDay,
    required this.settlementDay,
  });

  String id;
  String bankId;
  int grossKurus;
  int commissionKurus;
  int netKurus;
  int saleDay;
  int settlementDay;

  Map<String, dynamic> toJson() => {
        'id': id,
        'bankId': bankId,
        'grossKurus': grossKurus,
        'commissionKurus': commissionKurus,
        'netKurus': netKurus,
        'saleDay': saleDay,
        'settlementDay': settlementDay,
      };

  factory CardSettlement.fromJson(Map<String, dynamic> j) => CardSettlement(
        id: j['id'] as String,
        bankId: j['bankId'] as String,
        grossKurus: _i(j, 'grossKurus'),
        commissionKurus: _i(j, 'commissionKurus'),
        netKurus: _i(j, 'netKurus'),
        saleDay: _i(j, 'saleDay'),
        settlementDay: _i(j, 'settlementDay'),
      );
}

/// Bankacılık durumu: vadesiz hesap bakiyeleri, müşteri ilişkileri ve POS.
///
/// Vadesiz hesap bakiyeleri toplam likit nakdin (asset.cash) bir kırılımıdır:
/// `toplam vadesiz bakiye <= asset.cash`. Serbest nakit = asset.cash - toplam vadesiz.
class BankingState {
  BankingState({
    required this.demandBalances,
    required this.relationships,
    required this.posBankId,
    required this.posStartedDay,
    required this.posNextFeeDay,
    required this.pendingCardSettlements,
    List<PaymentCard>? cards,
  }) : cards = cards ?? [];

  factory BankingState.empty() => BankingState(
        demandBalances: {},
        relationships: {},
        posBankId: null,
        posStartedDay: 0,
        posNextFeeDay: 0,
        pendingCardSettlements: [],
        cards: [],
      );

  Map<String, int> demandBalances;
  Map<String, BankRelationship> relationships;
  String? posBankId;
  int posStartedDay;
  int posNextFeeDay;
  List<CardSettlement> pendingCardSettlements;
  List<PaymentCard> cards;

  List<PaymentCard> cardsOfBank(String bankId) => cards.where((c) => c.bankId == bankId).toList();

  int get totalDemand => demandBalances.values.fold<int>(0, (a, b) => a + b);

  bool hasAccount(String bankId) => demandBalances.containsKey(bankId);

  int demandOf(String bankId) => demandBalances[bankId] ?? 0;

  int get pendingPosNetKurus => pendingCardSettlements.fold<int>(0, (a, s) => a + s.netKurus);

  Map<String, dynamic> toJson() => {
        'demandBalances': demandBalances,
        'relationships': {for (final e in relationships.entries) e.key: e.value.toJson()},
        'posBankId': posBankId,
        'posStartedDay': posStartedDay,
        'posNextFeeDay': posNextFeeDay,
        'pendingCardSettlements': pendingCardSettlements.map((e) => e.toJson()).toList(),
        'cards': cards.map((e) => e.toJson()).toList(),
      };

  factory BankingState.fromJson(Map<String, dynamic>? j) {
    if (j == null) return BankingState.empty();
    final rawRel = (j['relationships'] as Map?) ?? const {};
    final rawSettlements = (j['pendingCardSettlements'] as List?) ?? const [];
    final rawDemand = (j['demandBalances'] as Map?) ?? const {};
    return BankingState(
      demandBalances: rawDemand.map((k, v) => MapEntry(k as String, (v as num).round())),
      relationships: rawRel.map(
        (k, v) => MapEntry(k as String, BankRelationship.fromJson(Map<String, dynamic>.from(v as Map))),
      ),
      posBankId: j['posBankId'] as String?,
      posStartedDay: _i(j, 'posStartedDay'),
      posNextFeeDay: _i(j, 'posNextFeeDay'),
      pendingCardSettlements: rawSettlements
          .map((e) => CardSettlement.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      cards: ((j['cards'] as List?) ?? const [])
          .map((e) => PaymentCard.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }
}
