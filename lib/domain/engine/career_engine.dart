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
  }
}
