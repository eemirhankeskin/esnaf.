import '../../core/money.dart';
import '../career/career_attendance.dart';
import '../career/career_rules.dart';
import '../content/content_models.dart';
import '../entities/game_state.dart';
import '../phone/phone_ops.dart';
import 'message_sink.dart';

/// NetWork. başvurularının günlük deterministik değerlendirmesi.
abstract final class CareerEngine {
  static void run({
    required GameState state,
    required GameContent content,
    required int targetDay,
  }) {
    for (final app in state.career.applications) {
      if (app.status != 'pending' || app.decisionDay > targetDay) continue;
      final job = content.jobsById[app.jobId];
      if (job == null) {
        app.status = 'rejected';
        app.note = 'İlan kaldırılmış.';
        continue;
      }
      if (CareerRules.meets(job, state.career)) {
        app.status = 'accepted';
        app.note = 'Başvurun kabul edildi. Teklifi NetWork. üzerinden kabul edebilirsin.';
        PhoneOps.pushNotification(
          state,
          appId: 'network',
          title: 'NetWork.',
          body: '${job.title} başvurun kabul edildi!',
        );
        pushMessage(
          state,
          maxInbox: content.balance.maxInbox,
          day: targetDay,
          category: 'genel',
          severity: 'success',
          title: 'İş başvurun kabul edildi',
          body: '${job.employer} · ${job.title} başvurun kabul edildi. NetWork. uygulamasından teklifi kabul edebilirsin.',
          target: 'network',
        );
      } else {
        app.status = 'rejected';
        app.note = CareerRules.rejectionReason(job, state.career);
        PhoneOps.pushNotification(
          state,
          appId: 'network',
          title: 'NetWork.',
          body: '${job.title} başvurun olumsuz sonuçlandı.',
        );
        pushMessage(
          state,
          maxInbox: content.balance.maxInbox,
          day: targetDay,
          category: 'genel',
          severity: 'info',
          title: 'İş başvurusu sonucu',
          body: '${job.title} başvurun olumsuz sonuçlandı. ${app.note}',
          target: 'network',
        );
      }
    }
    _maybeOvertimeOffer(state: state, content: content, targetDay: targetDay);
  }

  /// Bazı işlerde (overtimeEligible) dönüşümlü olarak ek mesai teklifi üretir.
  /// Teklif yalnızca o gün geçerlidir; kabul/red İşim uygulamasından yapılır.
  static void _maybeOvertimeOffer({
    required GameState state,
    required GameContent content,
    required int targetDay,
  }) {
    final career = state.career;
    if (career.overtimeOfferDay >= 0 && !career.overtimeAccepted && career.overtimeOfferDay < targetDay) {
      CareerAttendance.clearOvertimeOffer(state);
    }
    final jobId = career.employedJobId;
    final job = jobId == null ? null : content.jobsById[jobId];
    if (job == null || !job.overtimeEligible) return;
    if (career.overtimeOfferDay >= 0 || career.overtimeAccepted) return;
    var sum = 0;
    for (final c in job.id.codeUnits) {
      sum = (sum + c) & 0x7fffffff;
    }
    if ((state.seed + targetDay * 7 + sum) % 3 != 0) return;
    final minutes = targetDay.isEven ? 180 : 120;
    final pay = job.overtimePayKurus(career.salaryRaiseBps, minutes);
    if (pay <= 0) return;
    career.overtimeOfferDay = targetDay;
    career.overtimeOfferMinutes = minutes;
    career.overtimeOfferPayKurus = pay;
    career.overtimeOfferJobId = job.id;
    career.overtimeAccepted = false;
    PhoneOps.pushNotification(
      state,
      appId: 'isim',
      title: 'Ek mesai teklifi',
      body: '${job.employer} · ${job.title}: Bugün $minutes dk ek mesai teklif ediliyor. Ek ücret ${formatMoney(pay, whole: true)}.',
    );
    pushMessage(
      state,
      maxInbox: content.balance.maxInbox,
      day: targetDay,
      category: 'genel',
      severity: 'info',
      title: 'Ek mesai teklifi',
      body: '${job.employer} · ${job.title}: Bugün $minutes dk ek mesai teklif ediliyor. '
          'Ek ücret: ${formatMoney(pay, whole: true)}. İşim uygulamasından kabul veya red edebilirsin.',
      target: 'isim',
    );
  }
}
