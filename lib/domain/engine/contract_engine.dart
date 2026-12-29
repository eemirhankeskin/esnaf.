import '../../core/money.dart';
import '../content/content_models.dart';
import '../entities/contracts.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../entities/social.dart';
import '../finance/ledger.dart';
import '../realestate/contract_math.dart';
import '../social/npc_events.dart';
import '../social/social_ops.dart';
import 'message_sink.dart';

/// Aktif kira sözleşmelerinin günlük işleyişi: yıllık artış, süre sonu yenilemesi,
/// kira ihlali/hukuki sonuçlar ve dönemsel bakım olayları.
abstract final class ContractEngine {
  /// Bakım olayının kaç günde bir oluşacağı (sözleşme başlangıcından itibaren).
  static const int maintenanceIntervalDays = 90;

  static void run({
    required GameState state,
    required GameContent content,
    required int targetDay,
    required LedgerWriter ledger,
  }) {
    final b = content.balance;
    final date = state.clock.dateForDayNumber(targetDay);
    for (final c in state.contracts.contracts) {
      if (!c.isLease || !c.isActive) continue;

      if (c.endDay > 0 && targetDay >= c.endDay) {
        final months = c.termMonths > 0 ? c.termMonths : 12;
        c.endDay += months * b.monthlyDays;
        pushMessage(
          state,
          maxInbox: b.maxInbox,
          day: targetDay,
          category: 'finans',
          severity: 'info',
          title: 'Kira sözleşmesi yenilendi',
          body: '${c.propertyName} için kira sözleşmesi $months ay daha uzatıldı. '
              'Aylık sözleşme kirası ${formatMoney(c.monthlyRentKurus, whole: true)}.',
          target: 'contracts',
        );
      }

      if (c.annualIncreaseBps > 0 && c.nextIncreaseDay > 0 && targetDay >= c.nextIncreaseDay) {
        c.monthlyRentKurus = c.monthlyRentKurus * (10000 + c.annualIncreaseBps) ~/ 10000;
        c.nextIncreaseDay += 365;
        pushMessage(
          state,
          maxInbox: b.maxInbox,
          day: targetDay,
          category: 'finans',
          severity: 'info',
          title: 'Kira artışı uygulandı',
          body: '${c.propertyName} sözleşmesinde yıllık %${(c.annualIncreaseBps / 100).round()} artış yapıldı. '
              'Yeni aylık sözleşme kirası ${formatMoney(c.monthlyRentKurus, whole: true)}.',
          target: 'contracts',
        );
      }

      _processBreach(
        state: state,
        content: content,
        lease: c,
        targetDay: targetDay,
        date: date,
        ledger: ledger,
      );
      _processMaintenanceEvent(
        state: state,
        content: content,
        lease: c,
        targetDay: targetDay,
        ledger: ledger,
      );
    }
  }

  static void _processBreach({
    required GameState state,
    required GameContent content,
    required Contract lease,
    required int targetDay,
    required DateTime date,
    required LedgerWriter ledger,
  }) {
    final b = content.balance;
    final rentBalance = state.finance.balance(Accounts.rentPayable);
    if (rentBalance >= 0) {
      lease.breachDays = 0;
      return;
    }
    // Ödeme günü sabahı henüz vadesi gelmemiş tahakkuklar ihlal sayılmaz.
    if (date.day == b.payDay) return;

    lease.breachDays += 1;
    if (lease.breachDays == 3) {
      _notifyLandlord(
        state: state,
        content: content,
        lease: lease,
        targetDay: targetDay,
        text: 'Kira ödemen 3 gündür gecikmede. En kısa sürede ödemeni bekliyorum; aksi halde sözleşme gereği hukuki yola başvuracağım.',
        memoryText: 'Kirayı ödemedin.',
        importance: 85,
        relationshipDelta: -4,
        trustDelta: -5,
      );
      pushMessage(
        state,
        maxInbox: b.maxInbox,
        day: targetDay,
        category: 'finans',
        severity: 'warning',
        title: 'Kira ihlali uyarısı',
        body: '${lease.propertyName} için kira 3 gündür ödenmedi. Gecikme sürerse hukuki tazminat doğar ve kredi notun düşer.',
        target: 'contracts',
      );
    }
    if (lease.breachDays > 0 && lease.breachDays % 7 == 0) {
      final fee = ContractMath.terminationPenaltyKurus(
        monthlyRentKurus: lease.monthlyRentKurus,
        cpiIndexMicros: state.economy.cpiIndexMicros,
        penaltyMonths: 2,
      );
      if (fee > 0) {
        ledger.post('lease_breach_fee', '${lease.propertyName} kira ihlali hukuki tazminatı', (tx) {
          tx.debit(Accounts.contractPenalty, fee);
          tx.credit(Accounts.otherPayable, fee);
        }, relatedId: lease.id);
      }
      state.finance.creditScore = (state.finance.creditScore - 15).clamp(b.creditScoreMin, b.creditScoreMax);
      _notifyLandlord(
        state: state,
        content: content,
        lease: lease,
        targetDay: targetDay,
        text: 'Kira borcun 7 gündür ödenmedi. Sözleşme ihlali nedeniyle hukuki işlem başlattım; '
            '${formatMoney(fee, whole: true)} tazminat borcuna eklendi.',
        memoryText: 'Hakkında hukuki işlem başlattı.',
        importance: 90,
        relationshipDelta: -8,
        trustDelta: -10,
      );
      pushMessage(
        state,
        maxInbox: b.maxInbox,
        day: targetDay,
        category: 'finans',
        severity: 'danger',
        title: 'Kira ihlali: hukuki işlem başlatıldı',
        body: '${lease.propertyName} için 7 gündür kira ödenmedi. ${formatMoney(fee, whole: true)} hukuki tazminat '
            'borcuna eklendi ve kredi notun 15 puan düştü. İhlal sürerken depozito iadesi yapılmaz.',
        target: 'contracts',
      );
    }
  }

  static void _processMaintenanceEvent({
    required GameState state,
    required GameContent content,
    required Contract lease,
    required int targetDay,
    required LedgerWriter ledger,
  }) {
    final elapsed = targetDay - lease.startDay;
    if (elapsed <= 0 || elapsed % maintenanceIntervalDays != 0) return;
    final b = content.balance;
    final monthly = ContractMath.effectiveMonthlyRent(lease.monthlyRentKurus, state.economy.cpiIndexMicros);
    final cost = monthly * 50 ~/ 100;
    if (lease.maintenanceResponsible == 'kiraci') {
      ledger.post('maintenance_repair', '${lease.propertyName} bakım onarım gideri', (tx) {
        tx.debit(Accounts.other, cost);
        tx.credit(Accounts.otherPayable, cost);
      }, relatedId: lease.id);
      pushMessage(
        state,
        maxInbox: b.maxInbox,
        day: targetDay,
        category: 'finans',
        severity: 'warning',
        title: 'Bakım onarım gideri',
        body: '${lease.propertyName} için dönemsel bakım yapıldı. Kira sözleşmesi gereği '
            '${formatMoney(cost, whole: true)} gider borcuna eklendi (bakım sorumluluğu kiracıda).',
        target: 'contracts',
      );
    } else {
      pushMessage(
        state,
        maxInbox: b.maxInbox,
        day: targetDay,
        category: 'finans',
        severity: 'info',
        title: 'Bakım mülk sahibinden',
        body: '${lease.propertyName} için dönemsel bakım yapıldı; ${formatMoney(cost, whole: true)} masraf '
            'sözleşme gereği mülk sahibi tarafından karşılandı.',
        target: 'contracts',
      );
    }
  }

  static void _notifyLandlord({
    required GameState state,
    required GameContent content,
    required Contract lease,
    required int targetDay,
    required String text,
    required String memoryText,
    required int importance,
    required int relationshipDelta,
    required int trustDelta,
  }) {
    NpcDef? landlord;
    for (final def in content.npcs) {
      if (def.dialogueKind == 'landlord' && def.linkedId == lease.propertyId) {
        landlord = def;
        break;
      }
    }
    if (landlord == null) return;
    final npc = SocialOps.ensureNpc(state, landlord);
    SocialOps.appendMessage(
      state,
      ChatMessage(
        id: state.allocateId('chat'),
        npcId: landlord.id,
        fromPlayer: false,
        text: text,
        day: targetDay,
        read: false,
        proactive: true,
      ),
    );
    NpcEvents.record(
      state,
      npc,
      day: targetDay,
      text: memoryText,
      importance: importance,
      relationshipDelta: relationshipDelta,
      trustDelta: trustDelta,
    );
  }
}
