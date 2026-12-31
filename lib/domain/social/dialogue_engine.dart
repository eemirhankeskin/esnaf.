import '../../core/money.dart';
import '../content/content_models.dart';
import '../engine/market_math.dart';
import '../entities/game_state.dart';
import '../entities/operations.dart';
import '../finance/bank_math.dart';
import '../realestate/property_market.dart';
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
    this.location,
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

  /// NPC bu yanıtla birlikte konum gönderiyorsa `{targetId, label, lat, lon}`.
  final Map<String, dynamic>? location;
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
      case 'mechanic':
        return _mechanicOptions(state, content, def, day);
      case 'tanidik':
        return _acquaintanceOptions(def, day);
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

  static List<DialogueOption> _acquaintanceOptions(NpcDef def, int day) {
    final job = def.role.isEmpty ? 'İşler' : def.role;
    return [
      DialogueOption(
        id: 'hal',
        label: 'Nasılsın?',
        playerText: 'Merhaba, nasılsın?',
        replyText: _pick([
          'İyiyim, teşekkür ederim. Sen nasılsın?',
          'Fena değilim, gün koşturmacayla geçiyor. Sen nasılsın?',
          'İyiyim, iyi ki sordun. Sen nasılsın?',
        ], def, day, 21),
        relationshipDelta: 1,
      ),
      DialogueOption(
        id: 'isler',
        label: 'İşler nasıl?',
        playerText: 'İşler nasıl gidiyor?',
        replyText: _pick([
          '$job işi güzel gidiyor; bu aralar yoğunum ama seviyorum.',
          '$job olarak çalışıyorum; fena değil, idare ediyoruz.',
          '$job işiyle uğraşıyorum işte; bazen yorucu ama alıştım.',
        ], def, day, 22),
        relationshipDelta: 2,
        trustDelta: 1,
      ),
      DialogueOption(
        id: 'hikaye',
        label: 'Biraz kendinden bahset',
        playerText: 'Bana biraz kendinden bahseder misin?',
        replyText: def.bio.isEmpty
            ? 'Anlatacak çok şey var; tanıştıkça öğrenirsin.'
            : '${def.bio} Vaktin olursa daha neler anlatırım.',
        relationshipDelta: 2,
        trustDelta: 2,
        cooldownDays: 3,
        memory: 'Sana hikâyesini anlattı.',
      ),
    ];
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
            ? _pick([
                'Çok sevinirim! Cumartesi öğleden sonra uygunum, bekliyorum.',
                'Tabii canım, hafta sonu gelsene; seni görünce çok sevinirim.',
                'Olur evladım, Cumartesi bize gel; güzel bir sofra kurarız.',
              ], def, day, 9)
            : _pick([
                'Harika olur! Cumartesi bir kahve içeriz, konuşacak çok şey var.',
                'Tabii, hafta sonu buluşalım; güzel bir kahve benden.',
                'Çok iyi fikir, Cumartesi görüşelim; ben de seni merak ediyordum.',
              ], def, day, 10),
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
            ? _pick([
                'Sen iyi ol da gerisi önemli değil. Yine de çok yorma kendini.',
                'İşler nasıl giderse gitsin, sağlığın her şeyden önemli evladım.',
                'Uğraşıp duruyorsun; biraz da kendine vakit ayır, yüzün solmasın.',
              ], def, day, 11)
            : _pick([
                'Dükkânı merak ediyorum, yakında uğrayıp bir şeyler alırım.',
                'İşler yolundadır inşallah; bir ara uğrayıp hem sohbet eder hem alışveriş yaparım.',
                'Sen o işi güzel yürütürsün; yakında uğrayıp raflara bakmak isterim.',
              ], def, day, 12),
        relationshipDelta: 1,
        trustDelta: 1,
        memory: 'İşlerden kısaca bahsettin.',
      ),
      DialogueOption(
        id: 'saglik',
        label: 'Kendine iyi bakıyor musun?',
        playerText: 'Kendine iyi bakıyor musun, sağlığın nasıl?',
        replyText: _pick([
          'Sağ ol evladım, iyiyim. Sen de çok yorma kendini, güzel yemek ye.',
          'İyiyim çok şükür; biraz bel ağrım var ama önemli değil. Sen nasılsın?',
          'İdare ediyorum işte; akşamları erken yatıyorum. Sen de dikkat et.',
        ], def, day, 3),
        relationshipDelta: 2,
        trustDelta: 1,
      ),
      DialogueOption(
        id: 'destek',
        label: 'Biraz moral desteği ister misin?',
        playerText: 'İşler bazen zor geliyor; senin bir tavsiyen var mı?',
        replyText: isFamily
            ? _pick([
                'Her şeyin başı sağlık. Sıkışırsan bize söyle, elimizden geleni yaparız.',
                'Sabırlı ol, dükkân işi yavaş yavaş oturur. Bir çay içmeye geliriz.',
              ], def, day, 4)
            : _pick([
                'Takma kafana, hepimiz zor günlerden geçiyoruz. Akşam bir tur atalım, kafan dağılır.',
                'Sen iyi bir esnafsın, müşteri bunu görüyor. Biraz nefes al, gerisi gelir.',
              ], def, day, 5),
        relationshipDelta: 3,
        trustDelta: 1,
        cooldownDays: 3,
        memory: 'Moral desteği istedi.',
      ),
      DialogueOption(
        id: 'konum',
        label: 'Konum paylaş',
        playerText: 'Neredesin? Konumunu atar mısın?',
        replyText: isFamily
            ? 'Tabii evladım, buradayım; konumumu gönderiyorum.'
            : 'Tabii, buradayım; buluşmak istersen konumumu paylaşıyorum.',
        relationshipDelta: 1,
        trustDelta: 1,
        cooldownDays: 1,
        memory: 'Konumunu paylaştı.',
        location: _meetLocationFor(def),
      ),
    ];
  }

  static Map<String, dynamic> _meetLocationFor(NpcDef def) {
    const spots = [
      {'label': 'Moda Sahili', 'lat': 40.9785, 'lon': 29.0250},
      {'label': 'Kadıköy Çarşı', 'lat': 40.9905, 'lon': 29.0275},
      {'label': 'Kadıköy İskelesi', 'lat': 40.9912, 'lon': 29.0230},
      {'label': 'Özgürlük Parkı', 'lat': 40.9835, 'lon': 29.0335},
      {'label': 'Bahariye Caddesi', 'lat': 40.9875, 'lon': 29.0290},
    ];
    var sum = 0;
    for (final c in def.id.codeUnits) {
      sum = (sum + c) & 0x7fffffff;
    }
    final spot = spots[sum % spots.length];
    return {
      'targetId': 'meet_${def.id}',
      'label': spot['label'],
      'lat': spot['lat'],
      'lon': spot['lon'],
    };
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
      DialogueOption(
        id: 'iban',
        label: 'IBAN ile transfer nasıl yapılır?',
        playerText: 'Size IBAN ile nasıl para gönderebilirim?',
        replyText: '${bank.name} uygulamasında Hesap → Banka/POS bölümüne gir, Para Gönder’i seç. '
            'Kayıtlı alıcılardan bizi seçebilir ya da IBAN’ı elle girebilirsin. Ödeme anında hesaba geçer.',
        trustDelta: 1,
      ),
      DialogueOption(
        id: 'taksit',
        label: 'Kredi taksitlerim ne durumda?',
        playerText: 'Kredi taksitlerim ve kalan borcum ne durumda?',
        replyText: () {
          final loans = state.finance.loans.where((l) => l.bankId == bank.id).toList();
          if (loans.isEmpty) return 'Bu bankada aktif kredin görünmüyor; limitin ${formatMoney(BankMath.bankLoanLimit(state, content, bank), whole: true)}.';
          final loan = loans.first;
          final days = loan.nextDueDay - state.day;
          return 'Kalan anaparan ${formatMoney(loan.outstandingPrincipalKurus, whole: true)}, aylık taksitin ${formatMoney(loan.installmentKurus, whole: true)}. '
              '${days <= 0 ? 'Taksitin gecikmiş görünüyor, gecikme maliyeti işliyor.' : 'Sonraki taksit ${loan.nextDueDay - state.day} gün sonra.'}';
        }(),
        trustDelta: 1,
      ),
      DialogueOption(
        id: 'vade',
        label: 'Hangi vadeli mevduat daha avantajlı?',
        playerText: 'Hangi vadeli mevduat seçeneğiniz daha avantajlı?',
        replyText: '30 günlük mevduat ${formatRateBps(BankMath.depositRateBps(state, content, bank, 30))} yıllık getiri sağlıyor; '
            'daha uzun vadelerde oran değişir. Vade sonunda anapara ve faiz vadesiz hesabına döner.',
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
    final featured = offers[(day + def.id.length) % offers.length];
    final featuredName = content.productName(featured.productId);
    final featuredIntro = _pick([
      '$featuredName bu hafta çok gidiyor; rafına koymak için iyi bir tercih olur.',
      '$featuredName için bu aralar talep iyi; raflarda bulunması müşteriyi memnun eder.',
      'Bu hafta öne çıkan ürünümüz $featuredName; stokta tutmanı öneririm.',
    ], def, day, 15);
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
        replyText: _pick([
          'Teslimat ${leads.first}–${leads.last} gün arasında değişir; minimum sipariş ${moqs.first}–${moqs.last} adet arasında. '
              'Peşin ödemede fiyatlar güncel maliyet endeksine göre hesaplanır.',
          'Teslimat süremiz genelde ${leads.first}–${leads.last} gün; minimum sipariş miktarı ${moqs.first}–${moqs.last} adet. '
              'Siparişi onayladığında ödeme peşin alınır.',
          'Teslimat ${leads.first} ila ${leads.last} gün sürüyor; en az ${moqs.first}, en çok ${moqs.last} adetlik sipariş verebilirsin. '
              'Fiyatlar güncel maliyet endeksine göre güncellenir.',
        ], def, day, 13),
        trustDelta: 1,
      ),
      DialogueOption(
        id: 'kalite',
        label: 'Ürünlerin kalitesi nasıl?',
        playerText: 'Sizin ürünlerinizin kalitesi ve tazeliği nasıl?',
        replyText: _pick([
          'Ürünlerimiz günlük gelir; ${content.productName(b.productId)} özellikle çok tazedir. Kutuları açmadan kontrol edebilirsin.',
          'Kaliteye önem veriyoruz; ${content.productName(b.productId)} en çok tercih edilen ürünümüz. Sorun çıkarsa hemen değiştiririz.',
        ], def, day, 6),
        relationshipDelta: 1,
        trustDelta: 1,
      ),
      DialogueOption(
        id: 'odeme',
        label: 'Ödeme ve teslim nasıl işliyor?',
        playerText: 'Sipariş ödemesi ve teslimat nasıl işliyor?',
        replyText: _pick([
          'Siparişi onayladığında tutar peşin olarak banka hesabından düşer, teslimat ${leads.first}–${leads.last} gün içinde dükkâna gelir. '
              'Acil ihtiyacın varsa en hızlı teslimli teklifi seçebilirsin.',
          'Ödeme sipariş onayında peşin alınır; ürünler ${leads.first}–${leads.last} gün içinde dükkânına ulaşır. '
              'Acelen varsa kısa teslim süreli tekliflere öncelik ver.',
          'Tutarı sipariş anında banka hesabından tahsil ediyoruz; teslimat ${leads.first}–${leads.last} gün sürüyor. '
              'Peşin çalıştığımız için fiyatlar net ve sürprizsiz.',
        ], def, day, 14),
        trustDelta: 1,
      ),
      DialogueOption(
        id: 'yeni_urun',
        label: 'Yeni ürün öneriniz var mı?',
        playerText: 'Bu aralar önerebileceğiniz yeni bir ürün var mı?',
        replyText: '$featuredIntro İstersen siparişini yazıyla da geçebilirsin: “${featured.minOrderQty} adet $featuredName”.',
        relationshipDelta: 1,
        trustDelta: 1,
        cooldownDays: 2,
        memory: 'Yeni ürün önerisi verdi.',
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
        ? _pick([
            'Maaşım piyasanın üzerinde, memnunum. İşimi severek yapıyorum.',
            'Maaşımdan memnunum; burada çalışmak bana güven veriyor.',
            'Piyasaya göre iyi kazanıyorum, teşekkür ederim. Daha da iyi çalışacağım.',
          ], def, day, 16)
        : ratio >= 0.9
            ? _pick([
                'İdare eder ama enflasyon zorluyor; yine de işimi aksatmam.',
                'Kötü değil ama fiyatlar arttıkça yetişmek zorlaşıyor. İşimi yine de seviyorum.',
                'Şimdilik idare ediyoruz; bereketli bir ay olursa biraz iyileşme isterim.',
              ], def, day, 17)
            : _pick([
                'Maaşım piyasanın altında kaldı; zam bekliyorum, biraz zorlanıyorum.',
                'Açıkçası maaş yetmiyor; piyasa seviyesine çıkarsa daha rahat çalışırım.',
                'Geçinmek gittikçe zorlaşıyor; maaşıma bir düzenleme yapılmasını isterim.',
              ], def, day, 18);
    return [
      DialogueOption(
        id: 'isler',
        label: 'Mağazada işler nasıl?',
        playerText: 'Mağazada işler nasıl gidiyor?',
        replyText: _pick([
          'Fena değil; memnuniyetim %${employee.satisfaction}, sadakatim %${employee.loyalty}. Müşteriler yoğun olduğunda yetişmek zor olabiliyor.',
          'İdare ediyor; moralim %${employee.satisfaction}, bağlılığım %${employee.loyalty} seviyesinde. Yoğun saatlerde el ayak yetişmiyor.',
          'Genelde iyi gidiyor; memnuniyetim %${employee.satisfaction}, sadakatim %${employee.loyalty}. Yine de bazen nefes almaya ihtiyaç oluyor.',
        ], def, day, 19),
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
      DialogueOption(
        id: 'musteri',
        label: 'Müşterilerle iletişimin nasıl?',
        playerText: 'Müşterilerle iletişimin nasıl gidiyor?',
        replyText: _pick([
          'Müşteriler genelde memnun; yoğun saatlerde kasada sıra oluyor ama yetişmeye çalışıyorum.',
          'İyi gidiyor; düzenli gelen müşteriler isimlerimizi öğrendi. Biraz daha hızlı olmak isterdim.',
        ], def, day, 7),
        relationshipDelta: 1,
        trustDelta: 1,
      ),
      DialogueOption(
        id: 'izin',
        label: 'Biraz dinlenmeye ihtiyacın var mı?',
        playerText: 'Biraz dinlenmeye ihtiyacın var mı, nasıl hissediyorsun?',
        replyText: employee.satisfaction < 50
            ? _pick([
                'Açıkçası biraz yoruldum; kısa bir mola iyi gelirdi. Yine de dükkânı yalnız bırakmak istemiyorum.',
                'Biraz dinlenmeye ihtiyacım var; on dakika otursam kendime gelirim.',
                'Yorgunum ama işler aksamasın diye idare ediyorum. Kısa bir mola iyi olurdu.',
              ], def, day, 20)
            : _pick([
                'İyiyim, teşekkür ederim. Bir çay molası yeter; sonrasında daha verimli çalışırım.',
                'Enerjim yerinde, sağ ol. Ara sıra kısa bir mola yeterli oluyor.',
                'İyiyim, dükkânda olmak hoşuma gidiyor. Desteğin için teşekkürler.',
              ], def, day, 21),
        relationshipDelta: 2,
        trustDelta: 1,
        loyaltyDelta: 1,
        cooldownDays: 3,
        memory: 'Dinlenme ihtiyacını sordu.',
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
    final asking = state.contracts.negotiatedRents[property.id] ?? PropertyMarket.currentRent(state, property);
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
        replyText: _pick([
          'Depozito ${property.depositMonths} ay. Sözleşmede süre, yıllık artış, erken fesih tazminatı ve bakım sorumluluğunu birlikte belirleriz. '
              'Uzun süre ve düzenli ödeme kabul edersen kirada esneklik tanırım.',
          'Depozito ${property.depositMonths} ay olarak alınıyor. Süre, yıllık artış ve bakım gibi maddeleri karşılıklı konuşuruz; uzun süreli kiracıya kolaylık sağlarım.',
          'Standart depozito ${property.depositMonths} ay. Erken çıkışta tazminat ve bakım sorumluluğu sözleşmede net yazılır; düzenli ödeme önceliğimiz.',
        ], def, day, 22),
        trustDelta: 1,
      ),
      DialogueOption(
        id: 'pazarlik',
        label: 'Kirada indirim mümkün mü?',
        playerText: 'Kirada biraz indirim yapman mümkün mü?',
        replyText: _pick([
          'Pazarlığa açığım; teklifini yaz. Örneğin "kirayı 45 bin yapalım" dersen değerlendiririm.',
          'Makul bir teklif gelirse oturur konuşuruz. “Kirayı 45 bin yapalım” gibi yazman yeterli.',
          'İndirim konuşulabilir ama hakkaniyetli olmalı. Somut bir rakam yazarsan bakalım.',
        ], def, day, 23),
        relationshipDelta: 1,
        trustDelta: 1,
        cooldownDays: 2,
      ),
      DialogueOption(
        id: 'bakim',
        label: 'Bakım ve tadilat işlerini kim yapıyor?',
        playerText: 'Bakım ve tadilat işlerini kim yapıyor, sorumluluk nasıl?',
        replyText: _pick([
          'Sözleşmede bakım sorumluluğu kiracıdaysa aylık kiranın %3’ü kadar bakım gideri oluşur; malikteyse masrafı ben karşılarım. '
              'Her 90 günde bakım kontrolü yapılır.',
          'Bakım kiracıdaysa kiranın %3’ü gider yazılır; bende kalırsa onarım masrafını ben üstlenirim. Dönemsel bakım her 90 günde bir yapılır.',
          'Anlaşmaya göre değişir: kiracı sorumluysa aylık kira üzerinden %3 bakım payı çıkar, malik sorumluysa masraf bana aittir.',
        ], def, day, 24),
        trustDelta: 1,
      ),
      DialogueOption(
        id: 'tapu',
        label: 'Dükkân satılık mı?',
        playerText: 'Bu dükkân satılık mı, satın almak mümkün mü?',
        replyText: property.isForSale
            ? 'Satılık; peşin fiyatı ${formatMoney(PropertyMarket.currentSalePrice(state, property), whole: true)}. Satın alırsan kira ödemezsin, bakım ve tadilat sana ait olur.'
            : 'Bu dükkân şu an satılık değil; yalnızca kiralık. İleride durum değişirse ilanı Sahibi.com’da güncellerim.',
        trustDelta: 1,
      ),
      DialogueOption(
        id: 'cevre',
        label: 'Konum ve çevre nasıl?',
        playerText: 'Dükkânın konumu ve çevresi nasıl, yaya trafiği yoğun mu?',
        replyText: _pick([
          '${property.name}, ${content.location(property.locationId).name} bölgesinde; yaya trafiği puanı ${content.location(property.locationId).baseTraffic}. '
              'Kapasite ${property.capacityUnits} birim, alan ${property.sizeM2} m².',
          'Konum ${content.location(property.locationId).name}: yaya trafiği ${content.location(property.locationId).baseTraffic} puan. '
              '${property.capacityUnits} birim kapasite ve ${property.sizeM2} m² alan sunuyor.',
          '${content.location(property.locationId).name} bölgesindeki ${property.name} için trafik puanı ${content.location(property.locationId).baseTraffic}; '
              'içeride ${property.sizeM2} m² ve ${property.capacityUnits} birimlik yer var.',
        ], def, day, 25),
        relationshipDelta: 1,
        trustDelta: 1,
      ),
    ];
  }

  static List<DialogueOption> _mechanicOptions(GameState state, GameContent content, NpcDef def, int day) {
    final cars = state.vehicles.vehicles;
    String statusText;
    if (cars.isEmpty) {
      statusText = 'Garajında henüz araç yok. Garaj uygulamasından sıfır ya da ikinci el araç alabilirsin; '
          'aldıktan sonra bakım için bana yazman yeterli.';
    } else {
      final lines = cars.take(4).map((v) {
        final label = v.isBroken ? 'arızalı' : 'kondisyon %${v.condition}';
        return '${v.name} (${v.plate}): $label';
      }).join(', ');
      statusText = 'Baktım, garajındaki araçlar şöyle: $lines. Bakım veya tamir için “bakım yap” ya da “tamir et” yazabilirsin.';
    }
    final minCost = content.cars.cars.isEmpty
        ? 0
        : content.cars.cars.map((c) => c.maintenanceCostKurus).reduce((a, b) => a < b ? a : b);
    return [
      DialogueOption(
        id: 'durum',
        label: 'Arabalarıma bakar mısın?',
        playerText: 'Usta, garajımdaki araçların durumu nasıl?',
        replyText: statusText,
        relationshipDelta: 1,
        trustDelta: 1,
      ),
      DialogueOption(
        id: 'fiyat',
        label: 'Bakım fiyatları nasıl?',
        playerText: 'Bakım ve tamir fiyatların nasıl?',
        replyText: 'Bakım ücreti aracın modeline göre değişir; en ekonomik bakım ${formatMoney(minCost, whole: true)} civarından başlar. '
            'Arıza varsa işçilik biraz artar. Aracına özel fiyatı Garaj uygulamasında görebilirsin.',
        trustDelta: 1,
      ),
      DialogueOption(
        id: 'tavsiye',
        label: 'Aracım için tavsiyen var mı?',
        playerText: 'Usta, aracımın bakımı için ne tavsiye edersin?',
        replyText: _pick([
          'Kondisyon %60’ın altına düşmeden bakım yaptır; arıza açtığında hem daha pahalı hem de yolda kalırsın.',
          'İkinci el alırken mutlaka kondisyonuna ve kilometresine bak. Düzenli yağ bakımı ömrü uzatır.',
          'Aracı zorlamadan kullan, lastik ve yağ kontrolünü ihmal etme. Arıza lambası yanmadan ustaya uğra.',
        ], def, day, 36),
        relationshipDelta: 1,
        trustDelta: 1,
      ),
    ];
  }

  static List<DialogueOption> _customerOptions(GameState state, GameContent content, NpcDef def, int day) {
    final priceIndex = MarketMath.priceIndexBps(state, content);
    final sat = state.customers.averageSatisfaction;
    final priceReply = priceIndex <= 9700
        ? _pick([
            'Fiyatlar çok uygun, mahallede en iyisi. Bu yüzden buradan alışveriş yapıyorum.',
            'Bu fiyatlarla başka yere bakmam; gerçekten uygun geliyor.',
            'Fiyatlarınız çok makul, bütçeme tam uyuyor. Memnunum.',
          ], def, day, 26)
        : priceIndex >= 10400
            ? _pick([
                'Doğrusu fiyatları biraz yüksek buluyorum; indirim olursa daha sık gelirim.',
                'Fiyatlar diğer yerlere göre yüksek kalmış; biraz uygun olsa daha çok alırım.',
                'Bütçemi zorluyor açıkçası; indirim yaparsanız sık sık uğrarım.',
              ], def, day, 27)
            : _pick([
                'Fiyatlar dengeli; kalite de iyiyse memnunum.',
                'Fena değil, orta seviyede. Kaliteye göre fiyat uygun sayılır.',
                'Fiyatlar normal; birkaç ürün indirime girse daha da keyifli olur.',
              ], def, day, 28);
    final experienceReply = sat >= 70
        ? _pick([
            'Personel ilgili, raflar düzenli; alışverişten memnun ayrılıyorum.',
            'Girdiğimde raflar düzenli, kasada kimse beklemiyor. Deneyim çok güzel.',
            'Dükkân ferah ve personel güler yüzlü; memnun kalıyorum.',
          ], def, day, 29)
        : sat < 50
            ? _pick([
                'Bazen aradığımı bulamıyorum, stoklar eksik kalıyor. Biraz daha özen istiyorum.',
                'Raflar dağınık olabiliyor, aradığımı bulmak zaman alıyor.',
                'Alışveriş biraz zahmetli; stoklar ve düzen gelişirse memnun kalırım.',
              ], def, day, 30)
            : _pick([
                'Fena değil, idare eder. Bazı günler raflar boş kalıyor.',
                'Orta karar; bazen kasa kalabalık oluyor ama genelde idare eder.',
                'İdare ediyor; düzenli gelirsem daha iyi olabilir.',
              ], def, day, 31);
    return [
      DialogueOption(
        id: 'sikayet',
        label: 'Bozuk ürün şikâyetini çöz',
        playerText: 'Merhaba, yaşadığınız sorun için üzgünüm. Fişinizle birlikte ürünü hemen değiştirelim.',
        replyText: _pick([
          'Çok teşekkürler, böyle bir yaklaşım beklemiyordum. Bundan sonra güvenle buradan alışveriş yapacağım.',
          'İlgilendiğiniz için sağ olun; sorun çözüldü, artık gönül rahatlığıyla gelirim.',
          'Böyle ilgili bir esnaf görünce seviniyorum. Teşekkürler, tekrar geleceğim.',
        ], def, day, 32),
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
        replyText: _pick([
          'Taze meyve-sebze ve indirimli ürünler daha çok olsa güzel olurdu. Çeşit artarsa daha sık uğrarım.',
          'Yeni atıştırmalık ve içecek çeşitleri gelse dükkânınız daha çekici olur.',
          'Kampanyalı ürünler görmek isterim; indirim köşesi olsa sık sık bakarım.',
        ], def, day, 33),
        relationshipDelta: 1,
        trustDelta: 1,
        cooldownDays: 1,
        memory: 'Ürün çeşidi önerisi verdi.',
      ),
      DialogueOption(
        id: 'selam',
        label: 'Nasılsınız, iyi misiniz?',
        playerText: 'Merhaba, nasılsınız? İyi misiniz?',
        replyText: _pick([
          'İyiyim teşekkür ederim, siz nasılsınız? Dükkânınız mahalleye çok yakıştı.',
          'Sağ olun, iyiyim. Alışverişe geldim, birazdan bakınırım.',
          'Fena değilim, yoğun bir gündü. Sizde bir şeyler var mı?',
        ], def, day, 8),
        relationshipDelta: 1,
        trustDelta: 1,
      ),
      DialogueOption(
        id: 'tekrar',
        label: 'Tekrar gelir misiniz?',
        playerText: 'Bizi tekrar ziyaret eder misiniz?',
        replyText: sat >= 65
            ? _pick([
                'Tabii ki, buradan memnunum. Hafta sonu yine uğrarım.',
                'Elbette, alışverişten keyif alıyorum; birkaç gün içinde tekrar gelirim.',
                'Seve seve; mahalledeki en rahat dükkân burası, yine geleceğim.',
              ], def, day, 34)
            : _pick([
                'Gelebilirim ama biraz daha çeşit ve uygun fiyat olursa daha sık gelirim.',
                'Tekrar uğramak isterim; fiyatlar ve çeşit biraz daha iyileşirse sık gelirim.',
                'Bakarız; dükkân biraz daha çeşitlenirse kapınızı daha sık çalarım.',
              ], def, day, 35),
        relationshipDelta: 1,
        trustDelta: 1,
        loyaltyDelta: 1,
        cooldownDays: 2,
        memory: 'Tekrar gelmeyi düşünüyor.',
      ),
    ];
  }
}
