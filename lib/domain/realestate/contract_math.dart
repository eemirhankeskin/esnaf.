import 'dart:math' as math;

import '../../core/money.dart';
import '../content/content_models.dart';
import '../entities/contracts.dart';

class LeaseAssessment {
  const LeaseAssessment({
    required this.approved,
    required this.askingRentKurus,
    required this.offeredRentKurus,
    required this.minAcceptableRentKurus,
    required this.concessionBps,
    required this.depositKurus,
    required this.penaltyMonths,
    required this.maintenanceBps,
    this.reason,
  });

  final bool approved;
  final int askingRentKurus;
  final int offeredRentKurus;
  final int minAcceptableRentKurus;

  /// Pazarlıkla kazanılan azami indirim (baz puan).
  final int concessionBps;
  final int depositKurus;
  final int penaltyMonths;

  /// Kiracı bakım üstlendiyse aylık kira üzerinden bakım oranı (baz puan).
  final int maintenanceBps;
  final String? reason;
}

/// Kira sözleşmelerinin tipli, deterministik kuralları. Pazarlık sonucu AI'ya bırakılmaz.
abstract final class ContractMath {
  static const leaseTermsMonths = [6, 12, 24, 36];
  static const increaseOptionsBps = [1000, 2000, 3000, 4000];
  static const depositOptionsMonths = [1, 2, 3];
  static const penaltyOptionsMonths = [0, 1, 2, 3];
  static const maintenanceOptions = ['kiraci', 'malik'];

  /// Kiracı bakımı üstlenirse aylık kiranın bu oranı kadar bakım gideri doğar (%3).
  static const tenantMaintenanceRateBps = 300;

  /// Seçilen maddelerin ev sahibine sağladığı tavizin baz puan karşılığı.
  static int concessionBps({
    required int termMonths,
    required int annualIncreaseBps,
    required int depositMonths,
    required String maintenanceResponsible,
    required int earlyTerminationPenaltyMonths,
  }) {
    var total = 0;
    // Uzun süreli sözleşme ev sahibine güvence verir.
    switch (termMonths) {
      case 6:
        total -= 200;
      case 12:
        total += 0;
      case 24:
        total += 300;
      case 36:
        total += 500;
    }
    // Her %5'lik artış farkı 100 baz puan taviz sayılır (referans %20).
    total += ((annualIncreaseBps - 2000) / 500).round() * 100;
    // Daha yüksek depozito daha düşük kira isteğine yol açar.
    switch (depositMonths) {
      case 1:
        total -= 100;
      case 2:
        total += 0;
      case 3:
        total += 100;
    }
    total += maintenanceResponsible == 'kiraci' ? 200 : -200;
    switch (earlyTerminationPenaltyMonths) {
      case 0:
        total -= 100;
      case 1:
        total += 0;
      case 2:
        total += 100;
      case 3:
        total += 200;
    }
    return total;
  }

  static int minAcceptableRentKurus(PropertyDef property, int concessionBps, {int? askingRentKurus}) {
    final discount = math.max(0, math.min(2000, concessionBps));
    final asking = askingRentKurus ?? property.monthlyRentKurus;
    return asking * (10000 - discount) ~/ 10000;
  }

  static LeaseAssessment assessLease({
    required PropertyDef property,
    required int offeredRentKurus,
    required int termMonths,
    required int annualIncreaseBps,
    required int depositMonths,
    required String maintenanceResponsible,
    required int earlyTerminationPenaltyMonths,
    int? askingRentKurus,
  }) {
    final asking = askingRentKurus ?? property.monthlyRentKurus;
    final concession = concessionBps(
      termMonths: termMonths,
      annualIncreaseBps: annualIncreaseBps,
      depositMonths: depositMonths,
      maintenanceResponsible: maintenanceResponsible,
      earlyTerminationPenaltyMonths: earlyTerminationPenaltyMonths,
    );
    final minAcceptable = minAcceptableRentKurus(property, concession, askingRentKurus: asking);
    final deposit = offeredRentKurus * depositMonths;
    final maintenanceBps = maintenanceResponsible == 'kiraci' ? tenantMaintenanceRateBps : 0;

    if (offeredRentKurus <= 0) {
      return LeaseAssessment(
        approved: false,
        askingRentKurus: asking,
        offeredRentKurus: offeredRentKurus,
        minAcceptableRentKurus: minAcceptable,
        concessionBps: concession,
        depositKurus: deposit,
        penaltyMonths: earlyTerminationPenaltyMonths,
        maintenanceBps: maintenanceBps,
        reason: 'Kira teklifi geçersiz.',
      );
    }
    if (offeredRentKurus < minAcceptable) {
      return LeaseAssessment(
        approved: false,
        askingRentKurus: asking,
        offeredRentKurus: offeredRentKurus,
        minAcceptableRentKurus: minAcceptable,
        concessionBps: concession,
        depositKurus: deposit,
        penaltyMonths: earlyTerminationPenaltyMonths,
        maintenanceBps: maintenanceBps,
        reason: '${property.landlordName} en az ${formatMoney(minAcceptable, whole: true)} kira istiyor. '
            'Daha uzun süre, yüksek artış, yüksek depozito, erken fesih tazminatı veya bakımı üstlenmek pazarlık gücünü artırır.',
      );
    }
    return LeaseAssessment(
      approved: true,
      askingRentKurus: asking,
      offeredRentKurus: offeredRentKurus,
      minAcceptableRentKurus: minAcceptable,
      concessionBps: concession,
      depositKurus: deposit,
      penaltyMonths: earlyTerminationPenaltyMonths,
      maintenanceBps: maintenanceBps,
    );
  }

  /// Enflasyon endeksiyle güncel aylık kira.
  static int effectiveMonthlyRent(int monthlyRentKurus, int cpiIndexMicros) =>
      (monthlyRentKurus * cpiIndexMicros / 1000000).round();

  static int terminationPenaltyKurus({
    required int monthlyRentKurus,
    required int cpiIndexMicros,
    required int penaltyMonths,
  }) =>
      effectiveMonthlyRent(monthlyRentKurus, cpiIndexMicros) * penaltyMonths;

  static int monthlyMaintenanceKurus({
    required int monthlyRentKurus,
    required int cpiIndexMicros,
    required String maintenanceResponsible,
  }) {
    if (maintenanceResponsible != 'kiraci') return 0;
    return effectiveMonthlyRent(monthlyRentKurus, cpiIndexMicros) * tenantMaintenanceRateBps ~/ 10000;
  }

  static String maintenanceLabel(String value) => value == 'kiraci' ? 'Kiracı' : 'Mülk sahibi';

  static List<ContractClause> buildLeaseClauses({
    required PropertyDef property,
    required String companyName,
    required int offeredRentKurus,
    required int depositMonths,
    required int depositKurus,
    required int termMonths,
    required int annualIncreaseBps,
    required int earlyTerminationPenaltyMonths,
    required String maintenanceResponsible,
    required String startDateLabel,
    required String endDateLabel,
  }) {
    final clauses = <ContractClause>[
      ContractClause(
        id: 'parties',
        kind: 'parties',
        title: 'Taraflar',
        description: 'Kiraya veren: ${property.landlordName} · Kiracı: $companyName',
      ),
      ContractClause(
        id: 'rent',
        kind: 'rent',
        title: 'Kira bedeli',
        description: 'Aylık kira ${formatMoney(offeredRentKurus, whole: true)}; her ayın 5\'inde ödenir.',
        params: {'monthlyRentKurus': offeredRentKurus},
      ),
      ContractClause(
        id: 'term',
        kind: 'term',
        title: 'Süre',
        description: '$termMonths ay ($startDateLabel – $endDateLabel). Süre sonunda aynı şartlarla yenilenir.',
        params: {'termMonths': termMonths},
      ),
      ContractClause(
        id: 'increase',
        kind: 'increase',
        title: 'Kira artışı',
        description: annualIncreaseBps == 0
            ? 'Yıllık kira artışı uygulanmaz.'
            : 'Her yıl kira bedeline %${(annualIncreaseBps / 100).round()} artış uygulanır.',
        params: {'annualIncreaseBps': annualIncreaseBps},
      ),
      ContractClause(
        id: 'deposit',
        kind: 'deposit',
        title: 'Depozito',
        description: '$depositMonths aylık depozito (${formatMoney(depositKurus, whole: true)}) sözleşme başında ödenir.',
        params: {'depositMonths': depositMonths, 'depositKurus': depositKurus},
      ),
      ContractClause(
        id: 'termination',
        kind: 'termination',
        title: 'Erken fesih',
        description: earlyTerminationPenaltyMonths == 0
            ? 'Erken fesih tazminatı yoktur.'
            : 'Kiracı erken çıkarsa $earlyTerminationPenaltyMonths aylık kira tutarında tazminat öder.',
        params: {'penaltyMonths': earlyTerminationPenaltyMonths},
      ),
      ContractClause(
        id: 'maintenance',
        kind: 'maintenance',
        title: 'Bakım ve tadilat',
        description: maintenanceResponsible == 'kiraci'
            ? 'Olağan bakım ve tadilat kiracıya aittir; aylık kira bedelinin %3\'ü kadar bakım gideri işler.'
            : 'Olağan bakım ve tadilat mülk sahibine aittir.',
        params: {'tenantPays': maintenanceResponsible == 'kiraci' ? 1 : 0},
      ),
    ];
    return clauses;
  }
}
