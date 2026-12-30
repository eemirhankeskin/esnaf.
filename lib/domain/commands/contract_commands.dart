import '../../core/game_exception.dart';
import '../../core/money.dart';
import '../content/content_models.dart';
import '../entities/contracts.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../finance/ledger.dart';
import '../realestate/contract_math.dart';
import '../realestate/property_market.dart';
import 'command_outcome.dart';

/// Kira ve gayrimenkul satın alma sözleşmeleri. Tüm sonuçlar tipli maddelerden ve
/// deterministik kurallardan gelir; muhasebe etkileri deftere işlenir.
abstract final class ContractCommands {
  static CommandOutcome signLease({
    required GameState base,
    required GameContent content,
    required String propertyId,
    required int offeredRentKurus,
    required int termMonths,
    required int annualIncreaseBps,
    required int depositMonths,
    required String maintenanceResponsible,
    required int earlyTerminationPenaltyMonths,
  }) {
    final property = content.propertiesById[propertyId];
    if (property == null) throw const GameException('Mülk ilanı bulunamadı.');
    if (base.store.owned) throw const GameException('Dükkânın sahibisin; taşınmak için önce yeni bir dükkâna geçmelisin.');
    if (base.store.propertyId == property.id) {
      throw GameException('Zaten ${property.name} içinde kiracısın. Taşınmak için başka bir ilan seç.');
    }
    if (!ContractMath.leaseTermsMonths.contains(termMonths)) {
      throw GameException('Sözleşme süresi ${ContractMath.leaseTermsMonths.join(', ')} aydan biri olmalı.');
    }
    if (!ContractMath.increaseOptionsBps.contains(annualIncreaseBps)) {
      throw const GameException('Kira artış oranı seçeneklerden biri olmalı.');
    }
    if (!ContractMath.depositOptionsMonths.contains(depositMonths)) {
      throw const GameException('Depozito 1, 2 veya 3 aylık olabilir.');
    }
    if (!ContractMath.penaltyOptionsMonths.contains(earlyTerminationPenaltyMonths)) {
      throw const GameException('Erken fesih tazminatı 0–3 ay arasında olmalı.');
    }
    if (!ContractMath.maintenanceOptions.contains(maintenanceResponsible)) {
      throw const GameException('Bakım sorumluluğu kiracı veya mülk sahibinde olmalı.');
    }
    if (base.reservedCapacityUnits > property.capacityUnits) {
      throw GameException(
        'Mevcut stok ve açık siparişlerin (${base.reservedCapacityUnits} birim) yeni dükkânın kapasitesine '
        '(${property.capacityUnits} birim) sığmıyor. Önce stok veya siparişleri azalt.',
      );
    }

    final negotiatedAsking = base.contracts.negotiatedRents[property.id] ?? PropertyMarket.currentRent(base, property);
    final assessment = ContractMath.assessLease(
      property: property,
      offeredRentKurus: offeredRentKurus,
      termMonths: termMonths,
      annualIncreaseBps: annualIncreaseBps,
      depositMonths: depositMonths,
      maintenanceResponsible: maintenanceResponsible,
      earlyTerminationPenaltyMonths: earlyTerminationPenaltyMonths,
      askingRentKurus: negotiatedAsking,
    );
    if (!assessment.approved) {
      throw GameException(assessment.reason ?? '${property.landlordName} teklifi kabul etmedi.');
    }

    final state = nextRevisionState(base);
    final b = content.balance;
    final ledger = LedgerWriter(state, txDay: state.currentDayNumber, maxRecentTransactions: b.maxRecentTransactions);
    final oldLease = state.contracts.activeLease;
    var penaltyKurus = 0;
    var oldDepositRefund = 0;
    var depositForfeited = false;

    if (oldLease != null) {
      if (oldLease.breachDays > 0) {
        // Kira ihlali nedeniyle depozito iade edilmez; tazminata mahsup edilir.
        depositForfeited = oldLease.depositKurus > 0;
        if (oldLease.depositKurus > 0) {
          ledger.post('lease_deposit_forfeit', '${oldLease.propertyName} kira ihlali nedeniyle depozito iade edilmedi', (tx) {
            tx.debit(Accounts.contractPenalty, oldLease.depositKurus);
            tx.credit(Accounts.rentDeposit, oldLease.depositKurus);
          }, relatedId: oldLease.id);
        }
      } else {
        oldDepositRefund = oldLease.depositKurus;
        if (oldDepositRefund > 0) {
          ledger.post('lease_deposit_refund', '${oldLease.propertyName} kira depozitosu iadesi', (tx) {
            tx.debit(Accounts.cash, oldDepositRefund);
            tx.credit(Accounts.rentDeposit, oldDepositRefund);
          }, relatedId: oldLease.id);
        }
      }
      penaltyKurus = ContractMath.terminationPenaltyKurus(
        monthlyRentKurus: oldLease.monthlyRentKurus,
        cpiIndexMicros: state.economy.cpiIndexMicros,
        penaltyMonths: oldLease.earlyTerminationPenaltyMonths,
      );
      if (penaltyKurus > 0) {
        if (!ledger.canAfford(penaltyKurus)) {
          throw GameException(
            'Mevcut sözleşmenin erken fesih tazminatı ${formatMoney(penaltyKurus, whole: true)}; '
            'kasada yeterli nakit yok (kullanılabilir: ${formatMoney(ledger.cash, whole: true)}).',
          );
        }
        ledger.post('lease_penalty', '${oldLease.propertyName} erken fesih tazminatı', (tx) {
          tx.debit(Accounts.contractPenalty, penaltyKurus);
          tx.credit(Accounts.cash, penaltyKurus);
        }, relatedId: oldLease.id);
      }
    }

    final depositKurus = assessment.depositKurus;
    if (depositKurus > 0) {
      if (!ledger.canAfford(depositKurus)) {
        throw GameException(
          'Yeni dükkân için ${formatMoney(depositKurus, whole: true)} depozito gerekiyor; '
          'kasada yeterli nakit yok (kullanılabilir: ${formatMoney(ledger.cash, whole: true)}).',
        );
      }
      ledger.post('lease_start', '${property.name} kira depozitosu', (tx) {
        tx.debit(Accounts.rentDeposit, depositKurus);
        tx.credit(Accounts.cash, depositKurus);
      });
    }

    if (oldLease != null) oldLease.status = 'terminated';

    final startDay = state.currentDayNumber;
    final endDay = startDay + termMonths * b.monthlyDays;
    final clock = state.clock;
    final startLabel = clock.shortDateForDayNumber(startDay);
    final endLabel = clock.shortDateForDayNumber(endDay);
    final contract = Contract(
      id: state.allocateId('contract'),
      kind: 'kira',
      propertyId: property.id,
      propertyName: property.name,
      title: 'Kira Sözleşmesi',
      landlordName: property.landlordName,
      startDay: startDay,
      endDay: endDay,
      termMonths: termMonths,
      monthlyRentKurus: offeredRentKurus,
      depositKurus: depositKurus,
      annualIncreaseBps: annualIncreaseBps,
      earlyTerminationPenaltyMonths: earlyTerminationPenaltyMonths,
      maintenanceResponsible: maintenanceResponsible,
      status: 'active',
      nextIncreaseDay: annualIncreaseBps > 0 ? startDay + 365 : 0,
      clauses: ContractMath.buildLeaseClauses(
        property: property,
        companyName: state.company.name,
        offeredRentKurus: offeredRentKurus,
        depositMonths: depositMonths,
        depositKurus: depositKurus,
        termMonths: termMonths,
        annualIncreaseBps: annualIncreaseBps,
        earlyTerminationPenaltyMonths: earlyTerminationPenaltyMonths,
        maintenanceResponsible: maintenanceResponsible,
        startDateLabel: startLabel,
        endDateLabel: endLabel,
      ),
    );
    state.contracts.contracts.add(contract);
    state.store
      ..propertyId = property.id
      ..locationId = property.locationId
      ..capacityUnits = property.capacityUnits
      ..owned = false;

    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: List.unmodifiable(ledger.journal),
      message: '${property.name} kiralandı. Aylık kira ${formatMoney(offeredRentKurus, whole: true)}'
          '${depositKurus > 0 ? ' · Depozito ${formatMoney(depositKurus, whole: true)}' : ''}.'
          '${depositForfeited ? ' Kira ihlali nedeniyle eski depozito iade edilmedi.' : ''}',
    );
  }

  /// Sahibi.com ilanını favorilere ekler veya çıkarır.
  static CommandOutcome toggleFavoriteProperty({
    required GameState base,
    required GameContent content,
    required String propertyId,
  }) {
    if (!content.propertiesById.containsKey(propertyId)) throw const GameException('Mülk ilanı bulunamadı.');
    final state = nextRevisionState(base);
    final favorites = state.contracts.favorites;
    final wasFavorite = favorites.contains(propertyId);
    if (wasFavorite) {
      favorites.remove(propertyId);
    } else {
      favorites.add(propertyId);
    }
    return CommandOutcome(
      state: state,
      journal: const [],
      message: wasFavorite ? 'İlan favorilerden çıkarıldı.' : 'İlan favorilere eklendi.',
    );
  }

  static CommandOutcome buyCurrentProperty({
    required GameState base,
    required GameContent content,
  }) {
    final property = content.propertiesById[base.store.propertyId];
    if (property == null) throw const GameException('Dükkân bilgisi bulunamadı.');
    if (base.store.owned) throw const GameException('Bu dükkân zaten sizindir.');
    if (!property.isForSale) throw GameException('${property.name} satılık değil.');

    final state = nextRevisionState(base);
    final b = content.balance;
    final ledger = LedgerWriter(state, txDay: state.currentDayNumber, maxRecentTransactions: b.maxRecentTransactions);
    final oldLease = state.contracts.activeLease;
    if (oldLease != null && oldLease.depositKurus > 0) {
      if (oldLease.breachDays > 0) {
        ledger.post('lease_deposit_forfeit', 'Kira ihlali nedeniyle depozito iade edilmedi', (tx) {
          tx.debit(Accounts.contractPenalty, oldLease.depositKurus);
          tx.credit(Accounts.rentDeposit, oldLease.depositKurus);
        }, relatedId: oldLease.id);
      } else {
        final refund = oldLease.depositKurus;
        ledger.post('lease_deposit_refund', 'Kira depozitosu iadesi', (tx) {
          tx.debit(Accounts.cash, refund);
          tx.credit(Accounts.rentDeposit, refund);
        }, relatedId: oldLease.id);
      }
    }
    final price = PropertyMarket.currentSalePrice(base, property);
    if (!ledger.canAfford(price)) {
      throw GameException(
        'Satın alma için ${formatMoney(price, whole: true)} gerekiyor. '
        'Kullanılabilir nakit: ${formatMoney(ledger.cash, whole: true)}.',
      );
    }
    ledger.post('property_purchase', '${property.name} satın alındı', (tx) {
      tx.debit(Accounts.property, price);
      tx.credit(Accounts.cash, price);
    });
    if (oldLease != null) oldLease.status = 'completed';
    state.store.owned = true;

    final contract = Contract(
      id: state.allocateId('contract'),
      kind: 'satin_alma',
      propertyId: property.id,
      propertyName: property.name,
      title: 'Gayrimenkul Satın Alma Sözleşmesi',
      landlordName: property.landlordName,
      startDay: state.currentDayNumber,
      endDay: 0,
      termMonths: 0,
      monthlyRentKurus: 0,
      depositKurus: 0,
      annualIncreaseBps: 0,
      earlyTerminationPenaltyMonths: 0,
      maintenanceResponsible: 'malik',
      status: 'completed',
      nextIncreaseDay: 0,
      clauses: [
        ContractClause(
          id: 'payment',
          kind: 'payment',
          title: 'Satın alma bedeli',
          description: '${formatMoney(price, whole: true)} peşin olarak ödendi.',
          params: {'priceKurus': price},
        ),
        ContractClause(
          id: 'ownership',
          kind: 'ownership',
          title: 'Mülkiyet devri',
          description: '${property.name} mülkiyeti ${state.company.name} adına geçti.',
        ),
        ContractClause(
          id: 'lease_end',
          kind: 'termination',
          title: 'Kira sözleşmesinin sonu',
          description: 'Mevcut kira sözleşmesi tazminatsız sona erdi; depozito iade edildi.',
        ),
      ],
    );
    state.contracts.contracts.add(contract);
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: List.unmodifiable(ledger.journal),
      message: '${property.name} satın alındı (${formatMoney(price, whole: true)}). Artık kira ödemiyorsun.',
    );
  }

  /// Sahibi.com "İlan ver": oyuncu kendi dükkânı için kira/satış ilanı yayınlar.
  static CommandOutcome createOwnListing({
    required GameState base,
    required GameContent content,
    required String kind,
    required int priceKurus,
  }) {
    if (kind != 'kira' && kind != 'satis') throw const GameException('İlan türü kira veya satış olmalı.');
    if (priceKurus <= 0) throw const GameException('İlan fiyatı sıfırdan büyük olmalı.');
    final property = content.propertiesById[base.store.propertyId];
    if (property == null) throw const GameException('Dükkân bilgisi bulunamadı.');
    final state = nextRevisionState(base);
    final listing = OwnListing(
      id: state.allocateId('ownlisting'),
      propertyId: property.id,
      kind: kind,
      priceKurus: priceKurus,
      day: state.currentDayNumber,
    );
    state.contracts.ownListings.add(listing);
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: const [],
      message: '${property.name} için ${kind == 'kira' ? 'kiralık' : 'satılık'} ilanın yayınlandı: ${formatMoney(priceKurus, whole: true)}.',
    );
  }

  /// Sahibi.com'da verilen kendi ilanını yayından kaldırır.
  static CommandOutcome removeOwnListing({
    required GameState base,
    required GameContent content,
    required String listingId,
  }) {
    final index = base.contracts.ownListings.indexWhere((l) => l.id == listingId && l.active);
    if (index < 0) throw const GameException('Aktif ilan bulunamadı.');
    final state = nextRevisionState(base);
    state.contracts.ownListings[index].active = false;
    LedgerMath.assertBalanced(state);
    return CommandOutcome(state: state, journal: const [], message: 'İlan yayından kaldırıldı.');
  }
}
