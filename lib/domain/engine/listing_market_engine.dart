import 'dart:math' as math;

import '../../core/game_random.dart';
import '../../core/money.dart';
import '../content/content_models.dart';
import '../entities/contracts.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../entities/social.dart';
import '../finance/ledger.dart';
import '../phone/phone_ops.dart';
import '../realestate/property_market.dart';
import '../social/social_ops.dart';
import 'message_sink.dart';

/// Sahibi.com ilan pazarı: oyuncunun yayındaki ilanlarına deterministik
/// alıcı/kiracı teklifleri üretir ve kabul edilmiş kira anlaşmalarının
/// aylık kira gelirini öder.
abstract final class ListingMarketEngine {
  /// Aynı ilanda aynı anda tutulabilecek en fazla bekleyen teklif.
  static const int maxPendingOffers = 2;

  /// İlanın yaşı (yayın günü hariç) bu değere ulaştıysa ilk teklif garanti edilir.
  static const int guaranteedFirstOfferDay = 2;

  static void run({
    required GameState state,
    required GameContent content,
    required int targetDay,
    required LedgerWriter ledger,
  }) {
    _payRentIncome(state: state, content: content, targetDay: targetDay, ledger: ledger);
    final rng = GameRandom(deriveSeed(state.seed, targetDay, RngStreams.listingMarket));
    for (final listing in state.contracts.ownListings) {
      if (!listing.active) continue;
      if (listing.offers.any((o) => o.isAccepted)) continue;
      _maybeGenerateOffer(
        state: state,
        content: content,
        listing: listing,
        targetDay: targetDay,
        rng: rng,
      );
    }
  }

  static void _payRentIncome({
    required GameState state,
    required GameContent content,
    required int targetDay,
    required LedgerWriter ledger,
  }) {
    for (final listing in state.contracts.ownListings) {
      if (listing.kind != 'kira') continue;
      for (final offer in listing.offers) {
        if (!offer.isAccepted || offer.nextPaymentDay <= 0) continue;
        if (targetDay < offer.nextPaymentDay) continue;
        final propertyName = content.propertiesById[listing.propertyId]?.name ?? listing.propertyId;
        ledger.post('rent_income', '$propertyName kira geliri (${offer.npcName})', (tx) {
          tx.debit(Accounts.cash, offer.amountKurus);
          tx.credit(Accounts.rentIncome, offer.amountKurus);
        }, relatedId: listing.id);
        offer.nextPaymentDay = targetDay + content.balance.monthlyDays;
        PhoneOps.pushNotification(
          state,
          appId: 'classifieds',
          title: 'Kira geliri hesabına yattı',
          body: '${offer.npcName} · $propertyName: ${formatMoney(offer.amountKurus, whole: true)}',
        );
        pushMessage(
          state,
          maxInbox: content.balance.maxInbox,
          day: targetDay,
          category: 'finans',
          severity: 'info',
          title: 'Kira geliri',
          body: '$propertyName için ${offer.npcName} adlı kiracıdan ${formatMoney(offer.amountKurus, whole: true)} '
              'kira geliri kasana yattı.',
          target: 'contracts',
        );
      }
    }
  }

  static void _maybeGenerateOffer({
    required GameState state,
    required GameContent content,
    required OwnListing listing,
    required int targetDay,
    required GameRandom rng,
  }) {
    final age = targetDay - listing.day;
    if (age <= 0) return;
    if (listing.pendingOffers.length >= maxPendingOffers) return;
    final property = content.propertiesById[listing.propertyId];
    if (property == null) return;
    final market = listing.kind == 'kira'
        ? PropertyMarket.currentRent(state, property)
        : PropertyMarket.currentSalePrice(state, property);
    if (market <= 0) return;

    final candidates = content.npcs
        .where((n) => n.category == 'musteri' && !listing.offers.any((o) => o.npcId == n.id))
        .toList();
    if (candidates.isEmpty) return;

    // İlan fiyatı piyasanın üstündeyse teklif seyrek, altındaysa sıktır.
    final ratioBps = listing.priceKurus * 10000 ~/ market;
    final chanceBps = (3200 - (ratioBps - 10000) * 45 ~/ 100).clamp(700, 6500);
    final urgent = listing.offers.isEmpty && age >= guaranteedFirstOfferDay;
    if (!urgent && !rng.chanceBps(chanceBps)) return;

    final npc = candidates[rng.range(0, candidates.length)];
    final anchor = math.min(listing.priceKurus, market * 105 ~/ 100);
    final discountBps = rng.range(400, 1401);
    final raw = anchor * (10000 - discountBps) ~/ 10000;
    final offerKurus = math.max(1, math.min(listing.priceKurus, _roundTo(raw, 1000)));
    final suffix = listing.kind == 'kira' ? ' / ay' : '';

    listing.offers.add(
      ListingOffer(
        id: state.allocateId('offer'),
        listingId: listing.id,
        npcId: npc.id,
        npcName: npc.name,
        kind: listing.kind,
        amountKurus: offerKurus,
        day: targetDay,
      ),
    );
    // Alıcı/kiracı adayı teklifini WhattApp üzerinden de yazar; kişisel mesaj
    // trafiği yalnızca WhattApp'ta görünür.
    SocialOps.ensureNpc(state, npc);
    SocialOps.appendMessage(
      state,
      ChatMessage(
        id: state.allocateId('chat'),
        npcId: npc.id,
        fromPlayer: false,
        text: listing.kind == 'kira'
            ? 'Merhaba, ${property.name} ilanınız için aylık ${formatMoney(offerKurus, whole: true)} teklif vermek istiyorum. Uygun olursa anlaşabiliriz.'
            : 'Merhaba, ${property.name} için ${formatMoney(offerKurus, whole: true)} teklif veriyorum. İlgilenirseniz sevinirim.',
        day: targetDay,
        read: false,
        proactive: true,
      ),
    );
    PhoneOps.pushNotification(
      state,
      appId: 'classifieds',
      title: 'Yeni ilan teklifi',
      body: '${npc.name}: ${formatMoney(offerKurus, whole: true)}$suffix',
    );
    pushMessage(
      state,
      maxInbox: content.balance.maxInbox,
      day: targetDay,
      category: 'finans',
      severity: 'info',
      title: 'İlanına yeni teklif',
      body: '${npc.name}, ${property.name} ilanına ${formatMoney(offerKurus, whole: true)}$suffix teklif verdi. '
          'Sahibi.com → İlan ver bölümünden yanıtlayabilirsin.',
      target: 'contracts',
    );
  }

  static int _roundTo(int value, int step) => ((value + step ~/ 2) ~/ step) * step;
}
