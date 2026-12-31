import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/core/game_exception.dart';
import 'package:is_simulasyonu/domain/commands/contract_commands.dart';
import 'package:is_simulasyonu/domain/entities/finance.dart';
import 'package:is_simulasyonu/domain/entities/game_state.dart';
import 'package:is_simulasyonu/domain/realestate/property_market.dart';

import '../test_helpers.dart';

void main() {
  final content = loadTestContent();

  GameState stableOwned() {
    final state = ownedStoreGame(content);
    // 30 günlük test pencerelerinde iflas etmemesi için ek nakit (özkaynak karşılığı).
    state.finance.accounts[Accounts.cash] = state.finance.accounts[Accounts.cash]! + 50000000;
    state.finance.accounts[Accounts.capital] = state.finance.accounts[Accounts.capital]! - 50000000;
    return state;
  }

  GameState publish(GameState base, {String kind = 'kira', int? priceKurus}) {
    final property = content.propertiesById[base.store.propertyId]!;
    final price = priceKurus ??
        (kind == 'kira' ? PropertyMarket.currentRent(base, property) : PropertyMarket.currentSalePrice(base, property));
    return ContractCommands.createOwnListing(base: base, content: content, kind: kind, priceKurus: price).state;
  }

  GameState withOffer(GameState base, {String kind = 'kira', int days = 3}) {
    var state = publish(base, kind: kind);
    for (var i = 0; i < days && state.contracts.ownListings.first.offers.isEmpty; i++) {
      state = runDays(content, state, 1).state;
    }
    return state;
  }

  test('ilan vermek dükkân sahibi olmayı gerektirir ve tek aktif ilan tutulur', () {
    final tenantState = fundedTestGame(content);
    expect(
      () => ContractCommands.createOwnListing(base: tenantState, content: content, kind: 'kira', priceKurus: 3000000),
      throwsA(isA<GameException>()),
    );

    final owned = publish(stableOwned());
    expect(owned.contracts.activeOwnListings, hasLength(1));
    expect(
      () => ContractCommands.createOwnListing(base: owned, content: content, kind: 'satis', priceKurus: 99000000),
      throwsA(isA<GameException>()),
    );
  });

  test('yayındaki ilana en geç 3 gün içinde teklif gelir, bildirim ve mail üretilir', () {
    var state = publish(stableOwned());
    final beforeNotifs = state.phone.notifications.length;
    final beforeInbox = state.inbox.length;
    for (var i = 0; i < 3 && state.contracts.ownListings.first.offers.isEmpty; i++) {
      state = runDays(content, state, 1).state;
    }
    final listing = state.contracts.ownListings.first;
    expect(listing.offers, isNotEmpty);
    final offer = listing.offers.first;
    expect(offer.isPending, isTrue);
    expect(offer.listingId, listing.id);
    expect(offer.kind, 'kira');
    expect(offer.amountKurus, greaterThan(0));
    expect(offer.amountKurus, lessThanOrEqualTo(listing.priceKurus));
    expect(offer.npcName, isNotEmpty);
    expect(state.phone.notifications.length, greaterThan(beforeNotifs));
    expect(
      state.phone.notifications.any((n) => n.appId == 'classifieds' && n.title == 'Yeni ilan teklifi'),
      isTrue,
    );
    expect(state.inbox.length, greaterThan(beforeInbox));
    expect(state.inbox.any((m) => m.title == 'İlanına yeni teklif'), isTrue);
    // Teklif sahibi kiracı/alıcı adayı aynı zamanda WhattApp'tan yazar.
    expect(
      state.social.messages.any((m) => m.npcId == offer.npcId && m.proactive && !m.fromPlayer && m.text.contains('teklif')),
      isTrue,
    );
  });

  test('kabul edilen kira teklifi ilanı kapatır ve her ay kira geliri öder', () {
    var state = withOffer(stableOwned(), kind: 'kira');
    final listing = state.contracts.ownListings.first;
    final offer = listing.offers.first;
    final accepted = ContractCommands.acceptListingOffer(
      base: state,
      content: content,
      listingId: listing.id,
      offerId: offer.id,
    );
    state = accepted.state;
    expect(state.contracts.activeOwnListings, isEmpty);
    final agreed = state.contracts.ownListings.first.acceptedOffer!;
    expect(agreed.status, 'accepted');
    expect(agreed.amountKurus, offer.amountKurus);
    expect(state.contracts.ownListings.first.offers.where((o) => o.isPending), isEmpty);
    expect(state.store.owned, isTrue);
    expect(state.finance.balance(Accounts.rentIncome), 0);
    expect(agreed.nextPaymentDay, state.currentDayNumber + content.balance.monthlyDays);

    final days = agreed.nextPaymentDay - state.day;
    state = runDays(content, state, days).state;
    expect(state.finance.balance(Accounts.rentIncome), -offer.amountKurus);
    expect(state.contracts.ownListings.first.acceptedOffer!.nextPaymentDay, agreed.nextPaymentDay + content.balance.monthlyDays);
    expect(state.phone.notifications.any((n) => n.title == 'Kira geliri hesabına yattı'), isTrue);
  });

  test('kabul edilen satış teklifi dükkânı devreder, nakit ve kâr/zarar doğru yazılır', () {
    var state = withOffer(stableOwned(), kind: 'satis');
    final bookValue = state.finance.balance(Accounts.property);
    final listing = state.contracts.ownListings.first;
    final offer = listing.offers.first;
    final cashBefore = state.finance.balance(Accounts.cash);
    final accepted = ContractCommands.acceptListingOffer(
      base: state,
      content: content,
      listingId: listing.id,
      offerId: offer.id,
    );
    state = accepted.state;
    expect(state.store.owned, isFalse);
    expect(state.finance.balance(Accounts.property), 0);
    expect(state.finance.balance(Accounts.cash), cashBefore + offer.amountKurus);
    final gain = offer.amountKurus - bookValue;
    if (gain > 0) {
      expect(state.finance.balance(Accounts.investmentGain), -gain);
    } else if (gain < 0) {
      expect(state.finance.balance(Accounts.investmentLoss), -gain);
    }
    expect(state.contracts.activeOwnListings, isEmpty);
    expect(state.contracts.contracts.any((c) => c.title == 'Gayrimenkul Satışı' && c.status == 'completed'), isTrue);
    expect(state.phone.notifications.any((n) => n.title == 'Dükkânın satıldı'), isTrue);
    // Dükkân artık oyuncunun değil; yeni ilan yayınlanamaz.
    expect(
      () => ContractCommands.createOwnListing(base: state, content: content, kind: 'satis', priceKurus: 90000000),
      throwsA(isA<GameException>()),
    );
  });

  test('satış, kabul edilmiş kira anlaşmasını sonlandırır ve kira geliri kesilir', () {
    var state = withOffer(stableOwned(), kind: 'kira');
    final rentListing = state.contracts.ownListings.first;
    state = ContractCommands.acceptListingOffer(
      base: state,
      content: content,
      listingId: rentListing.id,
      offerId: rentListing.offers.first.id,
    ).state;
    expect(state.contracts.agreedOwnListings.single.acceptedOffer!.isAccepted, isTrue);

    // Kira anlaşması varken dükkân satışa çıkarılabilir.
    state = publish(state, kind: 'satis');
    for (var i = 0; i < 3; i++) {
      if (state.contracts.activeOwnListings.first.offers.isNotEmpty) break;
      state = runDays(content, state, 1).state;
    }
    final saleListing = state.contracts.activeOwnListings.first;
    state = ContractCommands.acceptListingOffer(
      base: state,
      content: content,
      listingId: saleListing.id,
      offerId: saleListing.offers.first.id,
    ).state;
    final rentOffer = state.contracts.ownListings.firstWhere((l) => l.id == rentListing.id).acceptedOffer!;
    expect(rentOffer.status, 'terminated');
    expect(rentOffer.nextPaymentDay, 0);

    // Sonraki aylarda kira geliri yazılmaz.
    final incomeBefore = state.finance.balance(Accounts.rentIncome);
    state = runDays(content, state, content.balance.monthlyDays + 2).state;
    expect(state.finance.balance(Accounts.rentIncome), incomeBefore);
  });

  test('teklifi reddetmek ilanı yayında bırakır; ilan kaldırılınca bekleyen teklifler kapanır', () {
    var state = withOffer(stableOwned(), kind: 'kira');
    final listing = state.contracts.ownListings.first;
    final offer = listing.offers.first;
    final cashBefore = state.finance.balance(Accounts.cash);
    final rejected = ContractCommands.rejectListingOffer(
      base: state,
      content: content,
      listingId: listing.id,
      offerId: offer.id,
    );
    state = rejected.state;
    expect(state.contracts.activeOwnListings, hasLength(1));
    expect(state.contracts.ownListings.first.offers.first.status, 'rejected');
    expect(state.finance.balance(Accounts.cash), cashBefore);
    expect(
      () => ContractCommands.acceptListingOffer(base: state, content: content, listingId: listing.id, offerId: offer.id),
      throwsA(isA<GameException>()),
    );

    final fresh = withOffer(stableOwned(), kind: 'kira');
    final listing2 = fresh.contracts.ownListings.first;
    expect(listing2.offers.first.isPending, isTrue);
    final removed = ContractCommands.removeOwnListing(base: fresh, content: content, listingId: listing2.id);
    expect(removed.state.contracts.activeOwnListings, isEmpty);
    expect(removed.state.contracts.ownListings.first.offers.where((o) => o.isPending), isEmpty);
  });

  test('karşı teklif: düşük teklif reddedilir, ilan fiyatı kabul edilir; sınırlar doğrulanır', () {
    final state = withOffer(stableOwned(), kind: 'kira');
    final listing = state.contracts.ownListings.first;
    final offer = listing.offers.first;
    expect(
      () => ContractCommands.counterListingOffer(
        base: state,
        content: content,
        listingId: listing.id,
        offerId: offer.id,
        counterKurus: offer.amountKurus,
      ),
      throwsA(isA<GameException>()),
    );
    expect(
      () => ContractCommands.counterListingOffer(
        base: state,
        content: content,
        listingId: listing.id,
        offerId: offer.id,
        counterKurus: listing.priceKurus + 1,
      ),
      throwsA(isA<GameException>()),
    );
    // Teklif ile ilan fiyatı arasındaki farkın %75'i istenir; NPC'nin kabul payı
    // en fazla %70 olduğundan bu karşı teklif reddedilir.
    final gap = listing.priceKurus - offer.amountKurus;
    expect(gap, greaterThan(0));
    expect(
      () => ContractCommands.counterListingOffer(
        base: state,
        content: content,
        listingId: listing.id,
        offerId: offer.id,
        counterKurus: offer.amountKurus + gap * 3 ~/ 4,
      ),
      throwsA(isA<GameException>()),
    );
    // Ret sonrası ilk teklif hâlâ bekliyor olmalı.
    expect(state.contracts.ownListings.first.offers.first.isPending, isTrue);

    // İlan fiyatı NPC'nin kabul tavanının üstünde kalır; farkın üçte biri kabul edilir.
    final counter = offer.amountKurus + gap ~/ 3;
    final accepted = ContractCommands.counterListingOffer(
      base: state,
      content: content,
      listingId: listing.id,
      offerId: offer.id,
      counterKurus: counter,
    );
    final agreed = accepted.state.contracts.ownListings.first.acceptedOffer!;
    expect(agreed.status, 'accepted');
    expect(agreed.amountKurus, counter);
    expect(accepted.state.contracts.activeOwnListings, isEmpty);
    expect(accepted.message, contains('anlaşıldı'));
  });
}
