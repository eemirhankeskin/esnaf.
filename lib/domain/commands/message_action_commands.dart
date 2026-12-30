import '../../core/game_exception.dart';
import '../../core/money.dart';
import '../content/content_models.dart';
import '../entities/social.dart';
import '../entities/game_state.dart';
import '../finance/ledger.dart';
import '../realestate/contract_math.dart';
import '../realestate/property_market.dart';
import '../social/chat_text_parser.dart';
import '../social/npc_events.dart';
import '../social/social_ops.dart';
import 'bank_commands.dart';
import 'banking_commands.dart';
import 'command_outcome.dart';
import 'market_commands.dart';
import 'vehicle_commands.dart';

/// Sohbet üzerinden yapılan işlemler: tedarikçiye yazılan sipariş, bankaya yazılan talimat
/// ve çalışan öneri mesajlarındaki “Sipariş Ver / İndirimi Uygula” düğmeleri.
abstract final class MessageActionCommands {
  static CommandOutcome sendChatText({
    required GameState base,
    required GameContent content,
    required String npcId,
    required String text,
  }) {
    final def = content.npcsById[npcId];
    if (def == null) throw const GameException('Kişi bulunamadı.');
    final trimmed = text.trim();
    if (trimmed.isEmpty) throw const GameException('Mesaj boş olamaz.');
    if (trimmed.length > 200) throw const GameException('Mesaj çok uzun (en fazla 200 karakter).');
    const supported = ['supplier', 'bank', 'landlord', 'mechanic'];
    if (!supported.contains(def.dialogueKind)) {
      throw const GameException('Bu kişi mesajla işlem yapmıyor; cevap seçeneklerini kullanabilirsin.');
    }

    CommandOutcome? action;
    var reply = '';
    try {
      if (def.dialogueKind == 'supplier') {
        final result = _supplierOrder(base: base, content: content, def: def, text: trimmed);
        action = result.$1;
        reply = result.$2;
      } else if (def.dialogueKind == 'bank') {
        final result = _bankInstruction(base: base, content: content, def: def, text: trimmed);
        action = result.$1;
        reply = result.$2;
      } else if (def.dialogueKind == 'landlord') {
        final result = _landlordNegotiation(base: base, content: content, def: def, text: trimmed);
        action = result.$1;
        reply = result.$2;
      } else {
        final result = _mechanicInstruction(base: base, content: content, def: def, text: trimmed);
        action = result.$1;
        reply = result.$2;
      }
    } on GameException catch (e) {
      final failed = nextRevisionState(base);
      _appendConversation(failed, def, trimmed, e.message);
      return CommandOutcome(state: failed, journal: const [], message: e.message);
    }

    final resultState = action.state;
    _appendConversation(resultState, def, trimmed, reply);
    LedgerMath.assertBalanced(resultState);
    return CommandOutcome(state: resultState, journal: action.journal, message: reply);
  }

  /// Çalışanın öneri mesajındaki işlem düğmesini uygular.
  static CommandOutcome executeChatAction({
    required GameState base,
    required GameContent content,
    required String npcId,
    required String messageId,
  }) {
    final def = content.npcsById[npcId];
    if (def == null) throw const GameException('Kişi bulunamadı.');
    final index = base.social.messages.indexWhere((m) => m.id == messageId && m.npcId == npcId);
    if (index < 0) throw const GameException('Mesaj bulunamadı.');
    final message = base.social.messages[index];
    if (!message.hasAction) throw const GameException('Bu mesajda yapılacak bir işlem yok.');
    if (message.actionDone) throw const GameException('Bu öneri zaten uygulandı.');
    final data = message.actionData ?? const <String, dynamic>{};

    CommandOutcome out;
    String reply;
    String memoryText;
    switch (message.actionKind) {
      case 'order':
        final offerId = data['offerId'] as String?;
        final quantity = (data['quantity'] as num?)?.round();
        if (offerId == null || quantity == null) throw const GameException('Sipariş bilgisi eksik.');
        out = MarketCommands.placeOrder(base: base, content: content, offerId: offerId, quantity: quantity);
        final productName = content.productName(content.offer(offerId).productId);
        reply = 'Harika patron, $quantity adet $productName siparişini verdim. Raflar dolacak.';
        memoryText = 'Sipariş önerisi uygulandı.';
      case 'discount':
        final productId = data['productId'] as String?;
        final newPrice = (data['newPriceKurus'] as num?)?.round();
        if (productId == null || newPrice == null) throw const GameException('İndirim bilgisi eksik.');
        out = MarketCommands.setPrice(base: base, content: content, productId: productId, priceKurus: newPrice);
        final productName = content.productName(productId);
        reply = 'Tamam patron, $productName fiyatını ${formatMoney(newPrice)} yaptım. Umarım müşteriler fark eder.';
        memoryText = 'İndirim önerisi uygulandı.';
      default:
        throw const GameException('Bilinmeyen mesaj işlemi.');
    }

    final state = out.state;
    final target = state.social.messages[index];
    target.actionDone = true;
    for (final m in state.social.messages) {
      if (m.npcId == npcId) m.read = true;
    }
    final npc = SocialOps.ensureNpc(state, def);
    npc.lastInteractionDay = state.currentDayNumber;
    npc.needLevel = (npc.needLevel - 15).clamp(0, 100);
    npc.addMemory(NpcMemory(day: state.currentDayNumber, text: memoryText, kind: 'event', importance: 45));
    SocialOps.appendMessage(
      state,
      ChatMessage(
        id: state.allocateId('chat'),
        npcId: npcId,
        fromPlayer: false,
        text: reply,
        day: state.currentDayNumber,
      ),
    );
    LedgerMath.assertBalanced(state);
    return CommandOutcome(state: state, journal: out.journal, message: out.message);
  }

  static (CommandOutcome, String) _supplierOrder({
    required GameState base,
    required GameContent content,
    required NpcDef def,
    required String text,
  }) {
    final supplierId = def.linkedId;
    if (supplierId == null) throw const GameException('Tedarikçi bilgisi bulunamadı.');
    final parsed = ChatTextParser.parseSupplierOrder(text, content);
    if (parsed.productId == null) {
      throw const GameException(
        'Hangi ürünü istediğini anlayamadım. Örnek: "yarına 20 tane cips istiyorum" veya "2 koli süt istiyorum".',
      );
    }
    if (parsed.quantity == null || parsed.quantity! <= 0) {
      throw const GameException('Kaç adet istediğini de yazmalısın. Örnek: "20 tane cips istiyorum".');
    }
    final product = content.product(parsed.productId!);
    final offers = (content.offersByProduct[product.id] ?? const <SupplierOfferDef>[])
        .where((o) => o.supplierId == supplierId)
        .toList();
    if (offers.isEmpty) {
      throw GameException('${content.supplierName(supplierId)} olarak ${product.name} satmıyoruz. Başka bir ürün deneyebilirsin.');
    }
    final offer = offers.first;
    var quantity = parsed.byCase ? parsed.quantity! * product.caseSize : parsed.quantity!;
    var note = '';
    if (quantity < offer.minOrderQty) {
      quantity = offer.minOrderQty;
      note = ' Minimum sipariş ${offer.minOrderQty} adet olduğu için miktarı $quantity adete yükselttim.';
    }
    if (quantity > content.balance.maxOrderQty) {
      throw GameException('Tek siparişte en fazla ${content.balance.maxOrderQty} adet alabilirsin.');
    }
    final out = MarketCommands.placeOrder(base: base, content: content, offerId: offer.id, quantity: quantity);
    final total = out.state.orders.last.totalCostKurus;
    final reply = '${product.name} için $quantity adet sipariş oluşturuldu (${formatMoney(total, whole: true)}). '
        '${offer.leadTimeDays} gün içinde teslim edilir.$note';
    return (out, reply);
  }

  static (CommandOutcome, String) _bankInstruction({
    required GameState base,
    required GameContent content,
    required NpcDef def,
    required String text,
  }) {
    final bankId = def.linkedId;
    final bank = bankId == null ? null : content.banksById[bankId];
    if (bankId == null || bank == null) throw const GameException('Banka bilgisi bulunamadı.');
    final norm = ChatTextParser.normalize(text);
    final amount = ChatTextParser.parseTlAmountKurus(norm);
    const help = 'Şunları yazabilirsin: "10.000 TL yatır", "5.000 TL çek", "50 bin TL kredi 12 ay", '
        '"30 gün vadeli 20 bin TL mevduat aç", "POS başvurusu".';

    if (norm.contains('pos')) {
      final out = BankingCommands.applyPos(base: base, content: content, bankId: bankId);
      return (out, out.message);
    }

    if (norm.contains('mevduat')) {
      if (amount == null) throw const GameException('Mevduat tutarını yazmalısın. Örnek: "30 gün vadeli 20 bin TL mevduat aç".');
      final termDays = ChatTextParser.parseDays(norm) ?? 30;
      final out = BankCommands.openDeposit(base: base, content: content, bankId: bankId, amountKurus: amount, termDays: termDays);
      return (out, out.message);
    }

    if (norm.contains('kredi')) {
      if (amount == null) throw const GameException('Kredi tutarını yazmalısın. Örnek: "50 bin TL kredi 12 ay".');
      final termMonths = ChatTextParser.parseMonths(norm) ?? 12;
      final out = BankCommands.takeLoan(base: base, content: content, bankId: bankId, amountKurus: amount, termMonths: termMonths);
      return (out, out.message);
    }

    if (norm.contains('yatir') || norm.contains('ekle')) {
      if (amount == null) throw const GameException('Yatıracağın tutarı yazmalısın. Örnek: "10.000 TL yatır".');
      if (base.banking.hasAccount(bankId)) {
        final out = BankingCommands.depositToDemand(base: base, content: content, bankId: bankId, amountKurus: amount);
        return (out, out.message);
      }
      final opened = BankingCommands.openDemandAccount(base: base, content: content, bankId: bankId);
      final out = BankingCommands.depositToDemand(base: opened.state, content: content, bankId: bankId, amountKurus: amount);
      return (out, '${bank.name} vadesiz hesabın açıldı ve ${formatMoney(amount, whole: true)} yatırıldı.');
    }

    if (norm.contains('cek') || norm.contains('cekil')) {
      if (amount == null) throw const GameException('Çekeceğin tutarı yazmalısın. Örnek: "5.000 TL çek".');
      final out = BankingCommands.withdrawFromDemand(base: base, content: content, bankId: bankId, amountKurus: amount);
      return (out, out.message);
    }

    throw GameException(help);
  }

  /// Mülk sahibiyle WhatsApp üzerinden kira pazarlığı. Teklif, sözleşme maddelerinin
  /// taviz puanlarına göre hesaplanan kabul sınırının üzerindeyse ilanda indirim uygulanır.
  static (CommandOutcome, String) _mechanicInstruction({
    required GameState base,
    required GameContent content,
    required NpcDef def,
    required String text,
  }) {
    final norm = ChatTextParser.normalize(text);
    final vehicles = base.vehicles.vehicles;
    const help = 'Şunları yazabilirsin: "durum" (araçlarına bakarım), "bakım yap" veya "tamir et".';
    if (vehicles.isEmpty) {
      throw const GameException('Henüz garajında araç yok. Garaj uygulamasından araç aldıktan sonra bakım için yazabilirsin.');
    }
    if (norm.contains('durum') || norm.contains('kontrol') || norm.contains('nasil') || norm.contains('hangi')) {
      final lines = vehicles.map((v) {
        final stateText = v.isBroken ? 'arızalı' : 'kondisyon %${v.condition}';
        return '${v.name} (${v.plate}): $stateText';
      }).join('\n');
      final state = nextRevisionState(base);
      return (CommandOutcome(state: state, journal: const [], message: ''), 'Baktım, garajındaki araçlar şöyle:\n$lines\nBakım için “bakım yap”, arıza için “tamir et” yaz.');
    }
    if (norm.contains('bakim') || norm.contains('yag') || norm.contains('servis') || norm.contains('tamir') || norm.contains('ariza') || norm.contains('bozuk')) {
      // Mesajda bir araç adı geçiyorsa onu seç; yoksa bakım bekleyen ilk aracı ustaya ver.
      String? vehicleId;
      for (final v in vehicles) {
        final carName = ChatTextParser.normalize(v.name);
        final firstWord = carName.split(' ').first;
        if (norm.contains(carName) || (firstWord.length >= 4 && norm.contains(firstWord))) {
          vehicleId = v.id;
          break;
        }
      }
      vehicleId ??= (vehicles.where((v) => v.isBroken || v.condition < 95).firstOrNull ?? vehicles.first).id;
      final out = VehicleCommands.serviceVehicle(base: base, content: content, vehicleId: vehicleId);
      final serviced = out.state.vehicles.vehicles.where((v) => v.id == vehicleId).firstOrNull;
      final reply = serviced != null
          ? '${serviced.name} hazır: ${out.message} Kondisyon %100, artık gönül rahatlığıyla binersin.'
          : 'Aracı elden geçirdim: ${out.message}';
      return (out, reply);
    }
    throw const GameException(help);
  }

  static (CommandOutcome, String) _landlordNegotiation({
    required GameState base,
    required GameContent content,
    required NpcDef def,
    required String text,
  }) {
    final propertyId = def.linkedId;
    final property = propertyId == null ? null : content.propertiesById[propertyId];
    if (property == null) throw const GameException('Mülk bilgisi bulunamadı.');
    if (base.store.propertyId == property.id && base.contracts.activeLease != null) {
      throw const GameException('Mevcut dükkânının sözleşmesi devam ediyor; indirim için sözleşme yenilenirken görüşürüz.');
    }
    final norm = ChatTextParser.normalize(text);
    final offered = ChatTextParser.parseTlAmountKurus(norm);
    if (offered == null) {
      throw const GameException('Teklif tutarını anlayamadım. Örnek: "kirayı 45 bin yapalım".');
    }
    final currentAsking = base.contracts.negotiatedRents[property.id] ?? PropertyMarket.currentRent(base, property);
    if (offered >= currentAsking) {
      throw GameException(
        'İstenen kira zaten ${formatMoney(currentAsking, whole: true)}; daha düşük bir teklif verirsen değerlendirebilirim.',
      );
    }
    final concession = ContractMath.concessionBps(
      termMonths: 12,
      annualIncreaseBps: 2000,
      depositMonths: property.depositMonths.clamp(1, 3),
      maintenanceResponsible: 'kiraci',
      earlyTerminationPenaltyMonths: 2,
    );
    final minAcceptable = ContractMath.minAcceptableRentKurus(property, concession, askingRentKurus: currentAsking);
    if (offered < minAcceptable) {
      throw GameException(
        '${formatMoney(offered, whole: true)} çok düşük. Bu şartlarda en az ${formatMoney(minAcceptable, whole: true)} kabul ederim; '
        'daha uzun süre, yüksek artış veya bakımı üstlenmek pazarlık gücünü artırır.',
      );
    }

    final state = nextRevisionState(base);
    state.contracts.negotiatedRents[property.id] = offered;
    final npc = SocialOps.ensureNpc(state, def);
    npc.relationship = (npc.relationship + 3).clamp(0, 100);
    npc.trust = (npc.trust + 2).clamp(0, 100);
    npc.addMemory(NpcMemory(day: state.currentDayNumber, text: 'Kirada anlaştınız.', kind: 'event', importance: 60));
    final reply = 'Anlaştık! ${property.name} için aylık kirayı ${formatMoney(offered, whole: true)} yaptım. '
        'Sahibi.com ilanında güncellendi; sözleşmeyi hazırlarken bu fiyat esas alınacak.';
    LedgerMath.assertBalanced(state);
    return (CommandOutcome(state: state, journal: const [], message: reply), reply);
  }

  static void _appendConversation(GameState state, NpcDef def, String playerText, String replyText) {
    for (final m in state.social.messages) {
      if (m.npcId == def.id) m.read = true;
    }
    final day = state.currentDayNumber;
    final npc = SocialOps.ensureNpc(state, def);
    SocialOps.appendMessage(
      state,
      ChatMessage(id: state.allocateId('chat'), npcId: def.id, fromPlayer: true, text: playerText, day: day),
    );
    SocialOps.appendMessage(
      state,
      ChatMessage(id: state.allocateId('chat'), npcId: def.id, fromPlayer: false, text: replyText, day: day),
    );
    npc.lastInteractionDay = day;
    npc.needLevel = (npc.needLevel - 10).clamp(0, 100);
    NpcEvents.record(
      state,
      npc,
      day: day,
      text: 'Seninle mesajla işlem yaptı.',
      importance: 30,
      kind: 'chat',
    );
  }
}
