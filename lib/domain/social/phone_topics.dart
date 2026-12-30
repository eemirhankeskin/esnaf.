import '../../core/money.dart';
import '../content/content_models.dart';
import '../engine/market_math.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../entities/operations.dart';
import '../finance/bank_math.dart';
import 'social_ops.dart';

/// Telefondaki "Şu konuda konuş" kısayolu: tuşa basınca arama başlar ve
/// görüşme sonunda ilgili sorun deterministik olarak çözülür.
class CallTopic {
  const CallTopic({
    required this.id,
    required this.label,
    required this.description,
    required this.reply,
    this.memoryText,
    this.relationshipDelta = 0,
    this.trustDelta = 0,
    this.loyaltyDelta = 0,
    this.needDelta = 0,
    this.satisfactionDelta = 0,
    this.reputationDelta = 0,
    this.segmentSatisfactionDelta = 0,
    this.bankPoints = 0,
    this.breachReliefDays = 0,
    this.cooldownDays = 1,
  });

  final String id;
  final String label;
  final String description;
  final String reply;
  final String? memoryText;
  final int relationshipDelta;
  final int trustDelta;
  final int loyaltyDelta;
  final int needDelta;
  final int satisfactionDelta;
  final int reputationDelta;
  final int segmentSatisfactionDelta;
  final int bankPoints;
  final int breachReliefDays;
  final int cooldownDays;
}

/// NPC'nin türüne ve mevcut durumuna göre telefondan konuşulabilecek konular.
List<CallTopic> callTopicsFor({
  required GameState state,
  required GameContent content,
  required NpcDef def,
}) {
  final topics = <CallTopic>[];
  switch (def.dialogueKind) {
    case 'family':
    case 'friend':
      final npc = SocialOps.viewNpc(state, def);
      final last = npc.lastInteractionDay == 0 ? 1 : npc.lastInteractionDay;
      final gap = (state.currentDayNumber - last).clamp(0, 999);
      topics.add(const CallTopic(
        id: 'hal_hatir',
        label: 'Hal hatır sor',
        description: 'Sesini duy, biraz sohbet et.',
        reply: 'Sesini duymak çok iyi geldi. İyi olduğunu bilmek içimi rahatlattı; kendine dikkat et.',
        memoryText: 'Telefonla hal hatır sordun.',
        relationshipDelta: 2,
        trustDelta: 1,
        needDelta: -20,
      ));
      if (gap >= 2 || npc.relationship < 70) {
        topics.add(const CallTopic(
          id: 'gonul_al',
          label: 'Gönlünü al',
          description: 'İhmal ettiğin için özür dile, ilişkiyi onar.',
          reply: 'Biraz kırgındım ama aradığına sevindim. Bir dahaki sefere daha sık görüşelim, tamam mı?',
          memoryText: 'Telefonla gönlünü aldın.',
          relationshipDelta: 6,
          trustDelta: 2,
          needDelta: -35,
          cooldownDays: 2,
        ));
      }
      break;
    case 'employee':
      final employee = _employeeFor(state, def);
      final market = MarketMath.marketSalary(state, content);
      if (employee != null && market > 0 && employee.salaryKurus < market) {
        topics.add(CallTopic(
          id: 'maas_konus',
          label: 'Maaş / zam konuş',
          description: 'Maaş ${formatMoney(employee.salaryKurus, whole: true)} · piyasa ${formatMoney(market, whole: true)}',
          reply: 'Beni dinlediğin için sağ ol patron. Zam konusunu ciddiye alman bile moralimi yükseltti; '
              'elimden gelenin en iyisini yapacağım.',
          memoryText: 'Maaş ve zam konusunu telefonda konuştunuz.',
          relationshipDelta: 3,
          trustDelta: 2,
          loyaltyDelta: 4,
          needDelta: -25,
          satisfactionDelta: 12,
        ));
      }
      topics.add(const CallTopic(
        id: 'moral_konus',
        label: 'Moralini yükselt',
        description: 'Çalışanın moralini ve bağlılığını güçlendir.',
        reply: 'Çok teşekkür ederim patron, iyi ki aradın. Şimdi daha istekli hissediyorum, işe dört elle sarılacağım.',
        memoryText: 'Telefonla moralini yükselttin.',
        relationshipDelta: 3,
        trustDelta: 1,
        loyaltyDelta: 3,
        needDelta: -20,
        satisfactionDelta: 8,
      ));
      break;
    case 'supplier':
      final supplierName = content.supplierName(def.linkedId ?? '');
      topics.add(CallTopic(
        id: 'siparis_konus',
        label: 'Sipariş hakkında konuş',
        description: 'Tedarikçinin beklentisini ve teslimatı netleştir.',
        reply: 'Araman iyi oldu. $supplierName olarak siparişini bekliyoruz; ihtiyacın olan ürünler için hemen hazırlığa başlarız.',
        memoryText: 'Tedarikçiyle telefonda siparişi konuştun.',
        relationshipDelta: 3,
        trustDelta: 2,
        needDelta: -25,
      ));
      break;
    case 'bank':
      final bank = def.linkedId == null ? null : content.banksById[def.linkedId];
      if (bank != null) {
        final limit = BankMath.bankLoanLimit(state, content, bank);
        topics.add(CallTopic(
          id: 'kredi_konus',
          label: 'Kredi / limit konuş',
          description: '${bank.name} limiti: ${formatMoney(limit, whole: true)}',
          reply: '${bank.name} olarak beni aradığın için teşekkürler. Kredi notun ${state.finance.creditScore}; '
              'uygun limit ve ödeme planını birlikte değerlendirebiliriz.',
          memoryText: '${bank.name} ile krediyi telefonda konuştun.',
          relationshipDelta: 1,
          trustDelta: 1,
          needDelta: -15,
          bankPoints: 4,
        ));
        final rate = formatRateBps(BankMath.depositRateBps(state, content, bank, 30));
        topics.add(CallTopic(
          id: 'mevduat_konus',
          label: 'Mevduat / faiz konuş',
          description: '30 günlük vadeli mevduat: $rate',
          reply: '${bank.name} mevduat fırsatlarını anlatayım: 30 günlük vadeli hesap $rate yıllık faiz getiriyor. '
              'Dilediğin zaman banka uygulamasından açabilirsin.',
          memoryText: '${bank.name} ile mevduatı telefonda konuştun.',
          relationshipDelta: 1,
          trustDelta: 1,
          needDelta: -15,
          bankPoints: 3,
        ));
      }
      break;
    case 'customer':
      topics.add(const CallTopic(
        id: 'sikayet_coz',
        label: 'Şikâyeti çöz',
        description: 'Müşterinin sorununu telefonda çöz, güvenini kazan.',
        reply: 'Beni aradığınız için teşekkür ederim. Sorunun bu kadar hızlı çözülmesi beni çok memnun etti; '
            'bundan sonra güvenle alışveriş yapacağım.',
        memoryText: 'Müşteri şikâyetini telefonda çözdün.',
        relationshipDelta: 4,
        trustDelta: 3,
        loyaltyDelta: 2,
        needDelta: -25,
        reputationDelta: 1,
        segmentSatisfactionDelta: 2,
        cooldownDays: 2,
      ));
      topics.add(const CallTopic(
        id: 'memnuniyet_konus',
        label: 'Memnuniyetini dinle',
        description: 'Müşterinin fikrini sor, bağlılığını artır.',
        reply: 'Düşüncelerimi sorduğunuz için sağ olun. Alışverişten genel olarak memnunum; önerilerim olursa yine söylerim.',
        memoryText: 'Müşterinin memnuniyetini telefonda dinledin.',
        relationshipDelta: 2,
        trustDelta: 1,
        needDelta: -15,
      ));
      break;
    case 'landlord':
      final lease = state.contracts.activeLease;
      final rentDebt = -state.finance.balance(Accounts.rentPayable);
      if (lease != null && (rentDebt > 0 || lease.breachDays > 0)) {
        topics.add(CallTopic(
          id: 'kira_konus',
          label: 'Kira borcunu konuş',
          description: rentDebt > 0 ? 'Ödenmemiş kira: ${formatMoney(rentDebt, whole: true)}' : 'Kira ihlali hakkında konuş',
          reply: 'Araman iyi oldu. Kirayı en kısa sürede ödemeni bekliyorum; bu görüşme üzerine sana biraz daha zaman tanıyorum.',
          memoryText: 'Kira borcu telefonda konuşuldu.',
          relationshipDelta: 2,
          trustDelta: 1,
          needDelta: -20,
          breachReliefDays: 2,
        ));
      }
      topics.add(const CallTopic(
        id: 'sozlesme_konus',
        label: 'Sözleşmeyi konuş',
        description: 'Kira ve bakım şartları hakkında bilgi al.',
        reply: 'Sözleşme şartlarını memnuniyetle anlatırım. Kira, bakım ve yenileme konularında anlaşmaya varabiliriz.',
        memoryText: 'Mülk sahibiyle sözleşmeyi telefonda konuştun.',
        relationshipDelta: 1,
        trustDelta: 1,
        needDelta: -10,
      ));
      break;
    default:
      topics.add(const CallTopic(
        id: 'hal_hatir',
        label: 'Hal hatır sor',
        description: 'Kısa bir telefon görüşmesi yap.',
        reply: 'Aradığın için sağ ol, iyiyim. Sen nasılsın?',
        memoryText: 'Telefonla hal hatır sordun.',
        relationshipDelta: 1,
        trustDelta: 1,
        needDelta: -10,
      ));
  }
  return topics;
}

Employee? _employeeFor(GameState state, NpcDef def) {
  for (final e in state.employees) {
    if (e.name == def.name) return e;
  }
  return state.employees.isEmpty ? null : state.employees.first;
}
