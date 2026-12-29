import '../../core/money.dart';
import '../content/content_models.dart';
import '../engine/market_math.dart';
import '../entities/game_state.dart';
import '../entities/operations.dart';
import '../finance/bank_math.dart';
import 'social_ops.dart';

/// Bir sohbet konusunun oyuncuya sunduğu hazır yanıt ve sonuçları.
class DialogueOption {
  const DialogueOption({
    required this.id,
    required this.label,
    required this.playerText,
    required this.replyText,
    this.relationshipDelta = 0,
    this.trustDelta = 0,
    this.loyaltyDelta = 0,
    this.reputationDelta = 0,
    this.satisfactionDelta = 0,
    this.cooldownDays = 0,
    this.memory,
  });

  final String id;
  final String label;
  final String playerText;
  final String replyText;
  final int relationshipDelta;
  final int trustDelta;
  final int loyaltyDelta;

  /// Şirket itibarına etki (müşteri diyaloglarında kullanılır).
  final int reputationDelta;

  /// Müşteri segmenti memnuniyetine etki (müşteri diyaloglarında kullanılır).
  final int satisfactionDelta;
  final int cooldownDays;
  final String? memory;
}

/// Deterministik, çevrimdışı kural tabanlı diyalog motoru.
/// LLM adaptörü eklendiğinde yalnızca metin üretimi değişecek; mekanik sonuçlar
/// yine burada tanımlı seçeneklerden gelecek.
abstract final class DialogueEngine {
  static List<DialogueOption> optionsFor({
    required GameState state,
    required GameContent content,
    required NpcDef def,
    int? currentDay,
  }) {
    final day = currentDay ?? state.currentDayNumber;
    final npc = SocialOps.viewNpc(state, def);
    final raw = _buildOptions(state, content, def, day);
    return raw.where((o) {
      if (o.cooldownDays <= 0) return true;
      final key = '${def.id}:${o.id}';
      final last = npc.topicLastUsedAt[key];
      return last == null || day - last >= o.cooldownDays;
    }).toList();
  }

  static DialogueOption? optionById({
    required GameState state,
    required GameContent content,
    required NpcDef def,
    required String optionId,
  }) {
    for (final o in optionsFor(state: state, content: content, def: def)) {
      if (o.id == optionId) return o;
    }
    return null;
  }

  static List<DialogueOption> _buildOptions(GameState state, GameContent content, NpcDef def, int day) {
    switch (def.dialogueKind) {
      case 'family':
      case 'friend':
        return _familyOptions(def, day);
      case 'bank':
        return _bankOptions(state, content, def, day);
      case 'supplier':
        return _supplierOptions(state, content, def, day);
      case 'employee':
        return _employeeOptions(state, content, def, day);
      case 'customer':
        return _customerOptions(state, content, def, day);
      case 'landlord':
        return _landlordOptions(state, content, def, day);
      default:
        return [
          DialogueOption(
            id: 'hal',
            label: 'Nasılsın?',
            playerText: 'Merhaba, nasılsın?',
            replyText: 'İyiyim, teşekkür ederim. Sen nasılsın?',
            relationshipDelta: 1,
          ),
        ];
    }
  }

  static String _pick(List<String> options, NpcDef def, int day, int salt) {
    var h = salt * 31 + day;
    for (final c in def.id.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return options[h % options.length];
  }

  static List<DialogueOption> _familyOptions(NpcDef def, int day) {
    final isFamily = def.dialogueKind == 'family';
    return [
      DialogueOption(
        id: 'hal',
        label: 'Nasılsın?',
        playerText: 'Nasılsın, nasıl gidiyor?',
        replyText: isFamily
            ? _pick([
                'İyiyim evladım, sen nasılsın? Kendine dikkat et.',
                'İyiyim canım; sesini duymak güzel. İşler yolunda mı?',
                'Bildiğin gibi işte; seni merak ediyorum. İyi misin?',
              ], def, day, 1)
            : _pick([
                'İyiyim ya, koşturmaca devam ediyor. Sen nasılsın?',
                'Fena değilim; dükkân nasıl gidiyor?',
                'İyiyim dostum, görüşmeyeli uzun oldu.',
              ], def, day, 2),
        relationshipDelta: 2,
        trustDelta: 1,
      ),
      DialogueOption(
        id: 'zaman',
        label: 'Bu hafta sonu görüşelim mi?',
        playerText: 'Bu hafta sonu görüşelim mi?',
        replyText: isFamily
            ? 'Çok sevinirim! Cumartesi öğleden sonra uygunum, bekliyorum.'
            : 'Harika olur! Cumartesi bir kahve içeriz, konuşacak çok şey var.',
        relationshipDelta: 4,
        trustDelta: 2,
        cooldownDays: 5,
        memory: 'Hafta sonu için sözleştiniz.',
      ),
      DialogueOption(
        id: 'isler',
        label: 'İşler nasıl gidiyor?',
        playerText: 'İşler nasıl gidiyor, merak ediyorum?',
        replyText: isFamily
            ? 'Sen iyi ol da gerisi önemli değil. Yine de çok yorma kendini.'
            : 'Dükkânı merak ediyorum, yakında uğrayıp bir şeyler alırım.',
        relationshipDelta: 1,
        trustDelta: 1,
        memory: 'İşlerden kısaca bahsettin.',
      ),
    ];
  }

  static List<DialogueOption> _bankOptions(GameState state, GameContent content, NpcDef def, int day) {
    final bank = def.linkedId == null ? null : content.banksById[def.linkedId];
    if (bank == null) {
      return const [
        DialogueOption(id: 'bilgi', label: 'Bilgi alabilir miyim?', playerText: 'Bilgi alabilir miyim?', replyText: 'Elbette, sizi dinliyorum.'),
      ];
    }
    final score = state.finance.creditScore;
    final deposit = BankMath.depositRateBps(state, content, bank, 30);
    final loan = BankMath.loanRateBps(state, content, bank);
    final commission = BankMath.posCommissionBps(state, bank);
    return [
      DialogueOption(
        id: 'oranlar',
        label: 'Güncel faiz oranlarınız?',
        playerText: 'Güncel mevduat ve kredi faiz oranlarınız nedir?',
        replyText: '${bank.name}: 30 günlük vadeli mevduat ${formatRateBps(deposit)}; size özel kredi faizi ${formatRateBps(loan)}. '
            '${bank.name} için asgari kredi notu ${bank.loanMinScore}.',
        trustDelta: 1,
      ),
      DialogueOption(
        id: 'kredi_notu',
        label: 'Kredi notum yeterli mi?',
        playerText: 'Kredi notum sizin bankanız için yeterli mi?',
        replyText: score >= bank.loanMinScore
            ? 'Notun $score (${BankMath.creditRatingLabel(score)}). ${bank.name} için asgari şartı karşılıyorsun; kredi limitini birlikte değerlendirebiliriz.'
            : 'Notun $score (${BankMath.creditRatingLabel(score)}). ${bank.name} en az ${bank.loanMinScore} istiyor; biraz daha güçlü bir ödeme geçmişiyle tekrar gel.',
        trustDelta: 1,
      ),
      DialogueOption(
        id: 'pos',
        label: 'POS komisyonunuz nedir?',
        playerText: 'POS komisyon oranınız ve hesaba geçiş süresi nedir?',
        replyText: '${bank.name} POS komisyonu ${formatRateBps(commission)}. Tahsilat '
            '${bank.posSettlementDays == 0 ? 'aynı gün' : '${bank.posSettlementDays} gün sonra'} hesaba geçer; aylık kullanım ücreti '
            '${bank.posMonthlyFeeKurus == 0 ? 'yok' : formatMoney(bank.posMonthlyFeeKurus, whole: true)}.',
        trustDelta: 1,
      ),
    ];
  }

  static List<DialogueOption> _supplierOptions(GameState state, GameContent content, NpcDef def, int day) {
    final supplierId = def.linkedId;
    final offers = supplierId == null ? const <SupplierOfferDef>[] : content.offers.where((o) => o.supplierId == supplierId).toList();
    if (offers.isEmpty) {
      return const [
        DialogueOption(id: 'bilgi', label: 'Bilgi alabilir miyim?', playerText: 'Bilgi alabilir miyim?', replyText: 'Elbette, sizi dinliyorum.'),
      ];
    }
    SupplierOfferDef? best;
    var bestSaving = -1 << 30;
    for (final offer in offers) {
      final p = content.product(offer.productId);
      final saving = p.baseWholesaleKurus - offer.baseUnitPriceKurus;
      if (saving > bestSaving) {
        bestSaving = saving;
        best = offer;
      }
    }
    final leads = offers.map((o) => o.leadTimeDays).toList()..sort();
    final moqs = offers.map((o) => o.minOrderQty).toList()..sort();
    final b = best!;
    return [
      DialogueOption(
        id: 'firsat',
        label: 'Bu hafta hangi ürün avantajlı?',
        playerText: 'Bu hafta hangi ürününüzde avantaj var?',
        replyText: '${content.productName(b.productId)} şu an bizde ${formatMoney(MarketMath.offerPrice(state, b))}. '
            'Minimum ${b.minOrderQty} adet, teslimat ${b.leadTimeDays} gün.',
        relationshipDelta: 1,
        trustDelta: 1,
      ),
      DialogueOption(
        id: 'teslimat',
        label: 'Teslimat ve sipariş şartları?',
        playerText: 'Teslim süreniz ve minimum sipariş miktarınız nedir?',
        replyText: 'Teslimat ${leads.first}–${leads.last} gün arasında değişir; minimum sipariş ${moqs.first}–${moqs.last} adet arasında. '
            'Peşin ödemede fiyatlar güncel maliyet endeksine göre hesaplanır.',
        trustDelta: 1,
      ),
    ];
  }

  static List<DialogueOption> _employeeOptions(GameState state, GameContent content, NpcDef def, int day) {
    final Employee? employee = state.employees.isEmpty ? null : state.employees.first;
    if (employee == null) {
      return const [
        DialogueOption(
          id: 'isler',
          label: 'Mağazada işler nasıl?',
          playerText: 'Mağazada işler nasıl?',
          replyText: 'Şu an mağazada çalışmıyorum; kadro boş görünüyor. Personel alırsan seve seve yardımcı olurum.',
        ),
      ];
    }
    final market = MarketMath.marketSalary(state, content);
    final ratio = market <= 0 ? 1.0 : employee.salaryKurus / market;
    final wageReply = ratio >= 1.05
        ? 'Maaşım piyasanın üzerinde, memnunum. İşimi severek yapıyorum.'
        : ratio >= 0.9
            ? 'İdare eder ama enflasyon zorluyor; yine de işimi aksatmam.'
            : 'Maaşım piyasanın altında kaldı; zam bekliyorum, biraz zorlanıyorum.';
    return [
      DialogueOption(
        id: 'isler',
        label: 'Mağazada işler nasıl?',
        playerText: 'Mağazada işler nasıl gidiyor?',
        replyText: 'Fena değil; memnuniyetim %${employee.satisfaction}, sadakatim %${employee.loyalty}. Müşteriler yoğun olduğunda yetişmek zor olabiliyor.',
        relationshipDelta: 1,
        trustDelta: 1,
      ),
      DialogueOption(
        id: 'maas',
        label: 'Maaşın yeterli mi?',
        playerText: 'Maaşın yeterli mi, biraz bahseder misin?',
        replyText: wageReply,
        trustDelta: 1,
        cooldownDays: 2,
        memory: 'Maaş konuşuldu.',
      ),
    ];
  }

  static List<DialogueOption> _landlordOptions(GameState state, GameContent content, NpcDef def, int day) {
    final property = def.linkedId == null ? null : content.propertiesById[def.linkedId];
    if (property == null) {
      return const [
        DialogueOption(id: 'bilgi', label: 'Bilgi alabilir miyim?', playerText: 'Bilgi alabilir miyim?', replyText: 'Elbette, sizi dinliyorum.'),
      ];
    }
    final asking = state.contracts.negotiatedRents[property.id] ?? property.monthlyRentKurus;
    final isCurrent = state.store.propertyId == property.id;
    return [
      DialogueOption(
        id: 'kira',
        label: 'Kira ne kadar?',
        playerText: 'Bu dükkânın kirası hakkında bilgi alabilir miyim?',
        replyText: '${property.name} için istenen aylık kira ${formatMoney(asking, whole: true)}. '
            '${isCurrent ? 'Mevcut sözleşmen devam ediyor; yenileme döneminde şartları konuşuruz.' : 'Daha düşük bir teklifin varsa bana yazabilirsin (ör. "kirayı 45 bin yapalım").'}',
        relationshipDelta: 1,
        trustDelta: 1,
      ),
      DialogueOption(
        id: 'sartlar',
        label: 'Sözleşme şartları nasıl?',
        playerText: 'Sözleşme şartları hakkında bilgi alabilir miyim?',
        replyText: 'Depozito ${property.depositMonths} ay. Sözleşmede süre, yıllık artış, erken fesih tazminatı ve bakım sorumluluğunu birlikte belirleriz. '
            'Uzun süre ve düzenli ödeme kabul edersen kirada esneklik tanırım.',
        trustDelta: 1,
      ),
      DialogueOption(
        id: 'pazarlik',
        label: 'Kirada indirim mümkün mü?',
        playerText: 'Kirada biraz indirim yapman mümkün mü?',
        replyText: 'Pazarlığa açığım; teklifini yaz. Örneğin "kirayı 45 bin yapalım" dersen değerlendiririm.',
        relationshipDelta: 1,
        trustDelta: 1,
        cooldownDays: 2,
      ),
    ];
  }

  static List<DialogueOption> _customerOptions(GameState state, GameContent content, NpcDef def, int day) {
    final priceIndex = MarketMath.priceIndexBps(state, content);
    final sat = state.customers.averageSatisfaction;
    final priceReply = priceIndex <= 9700
        ? 'Fiyatlar çok uygun, mahallede en iyisi. Bu yüzden buradan alışveriş yapıyorum.'
        : priceIndex >= 10400
            ? 'Doğrusu fiyatları biraz yüksek buluyorum; indirim olursa daha sık gelirim.'
            : 'Fiyatlar dengeli; kalite de iyiyse memnunum.';
    final experienceReply = sat >= 70
        ? 'Personel ilgili, raflar düzenli; alışverişten memnun ayrılıyorum.'
        : sat < 50
            ? 'Bazen aradığımı bulamıyorum, stoklar eksik kalıyor. Biraz daha özen istiyorum.'
            : 'Fena değil, idare eder. Bazı günler raflar boş kalıyor.';
    return [
      DialogueOption(
        id: 'sikayet',
        label: 'Bozuk ürün şikâyetini çöz',
        playerText: 'Merhaba, yaşadığınız sorun için üzgünüm. Fişinizle birlikte ürünü hemen değiştirelim.',
        replyText: 'Çok teşekkürler, böyle bir yaklaşım beklemiyordum. Bundan sonra güvenle buradan alışveriş yapacağım.',
        relationshipDelta: 4,
        trustDelta: 3,
        loyaltyDelta: 2,
        reputationDelta: 1,
        satisfactionDelta: 2,
        cooldownDays: 3,
        memory: 'Bozuk ürün şikâyeti çözüldü.',
      ),
      DialogueOption(
        id: 'fiyat',
        label: 'Fiyatlarımız hakkında ne düşünüyorsun?',
        playerText: 'Fiyatlarımız hakkında ne düşünüyorsun?',
        replyText: priceReply,
        relationshipDelta: priceIndex >= 10400 ? -1 : 2,
        trustDelta: priceIndex >= 10400 ? 0 : 1,
        memory: 'Fiyatlar hakkında görüşünü paylaştı.',
      ),
      DialogueOption(
        id: 'deneyim',
        label: 'Alışveriş deneyimin nasıl?',
        playerText: 'Alışveriş deneyimin nasıl, memnun musun?',
        replyText: experienceReply,
        relationshipDelta: 1,
        trustDelta: sat >= 50 ? 1 : 0,
        memory: 'Alışveriş deneyimini anlattı.',
      ),
      DialogueOption(
        id: 'oneri',
        label: 'Ürünler hakkında önerin var mı?',
        playerText: 'Ürünlerimiz hakkında bir önerin var mı?',
        replyText: 'Taze meyve-sebze ve indirimli ürünler daha çok olsa güzel olurdu. Çeşit artarsa daha sık uğrarım.',
        relationshipDelta: 1,
        trustDelta: 1,
        cooldownDays: 1,
        memory: 'Ürün çeşidi önerisi verdi.',
      ),
    ];
  }
}
