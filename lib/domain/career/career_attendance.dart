import '../../core/game_clock.dart';
import '../content/content_models.dart';
import '../engine/message_sink.dart';
import '../entities/game_state.dart';
import '../map/map_travel.dart';
import '../phone/phone_ops.dart';

/// İşe gidiş, çalışma saatleri, geç kalma/azar ve izin kuralları.
/// Tamamen deterministiktir; gerçek saat kullanmaz.
abstract final class CareerAttendance {
  /// İş yerinde sayılmak için iş yeri koordinatına azami uzaklık (km).
  static const double workplaceRadiusKm = 0.08;

  static const int raiseCooldownDays = 30;
  static const int raiseMinShifts = 5;
  static const int raiseStepBps = 1000;
  static const int raiseMaxBps = 10000;

  /// Ek mesai enerji maliyeti.
  static const int overtimeEnergyCost = 6;

  /// Vardiyaya en fazla bu kadar dakika geç başlanabilir (2 saat).
  static const int maxLateMinutes = 120;

  /// Bekleyen/kabul edilmiş ek mesai teklifini temizler.
  static void clearOvertimeOffer(GameState state) {
    final c = state.career;
    c.overtimeOfferDay = -1;
    c.overtimeOfferMinutes = 0;
    c.overtimeOfferPayKurus = 0;
    c.overtimeOfferJobId = null;
    c.overtimeAccepted = false;
  }

  /// Ek mesaiyi kabul etmenin önündeki engel; yoksa null.
  static String? overtimeBlockReason(GameState state, GameContent content) {
    final jobId = state.career.employedJobId;
    if (jobId == null) return 'Şu an çalıştığın bir iş yok.';
    final job = content.jobsById[jobId];
    if (job == null) return 'Çalıştığın iş ilanı bulunamadı.';
    final career = state.career;
    if (career.overtimeAccepted) return 'Ek mesai zaten kabul edildi.';
    if (career.overtimeOfferDay < 0 || career.overtimeOfferJobId != job.id) return 'Şu an ek mesai teklifi yok.';
    if (state.day != career.overtimeOfferDay) return 'Ek mesai teklifinin süresi doldu.';
    if (state.time.isAction) return 'Zaten bir eylem sürüyor.';
    if (!isAtWorkplace(state, job)) return 'Ek mesai için iş yerinde olmalısın.';
    if (state.social.player.energy < overtimeEnergyCost) {
      return 'Ek mesai için enerjin yetersiz (gereken $overtimeEnergyCost).';
    }
    final bankId = career.salaryBankId;
    final bank = bankId == null ? null : content.banksById[bankId];
    if (bankId == null || bank == null || !state.banking.hasAccount(bankId)) {
      return 'Ek mesai ücretini alabilmek için önce bir bankada vadesiz hesap açıp İşim uygulamasından maaş hesabını seçmelisin.';
    }
    return null;
  }

  static bool isAtWorkplace(GameState state, JobDef job, {double? lat, double? lon}) {
    final d = MapTravelMath.distanceKm(
      lat ?? state.worldMap.lat,
      lon ?? state.worldMap.lon,
      job.workplaceLat,
      job.workplaceLon,
    );
    return d <= workplaceRadiusKm;
  }

  /// [timeDayIndex] (0 tabanlı oyun günü) seçili haftalık izin gününe mi denk geliyor?
  static bool isOnLeave(GameState state, int timeDayIndex) {
    final weekday = state.clock.dateForUpcoming(timeDayIndex).weekday;
    return state.career.weeklyLeaveDay == weekday;
  }

  /// Yürüyerek iş yerine ulaşım teklifi (güncel konumdan).
  static TravelQuote commuteQuote(GameState state, JobDef job) => MapTravelMath.quote(
        'walk',
        state.worldMap.lat,
        state.worldMap.lon,
        job.workplaceLat,
        job.workplaceLon,
      );

  /// Vardiyanın başlatılamama nedeni; başlatılabilirse null.
  static String? shiftBlockReason(
    GameState state,
    GameContent content, {
    bool checkSchedule = true,
    bool checkWorkplace = true,
  }) {
    final jobId = state.career.employedJobId;
    if (jobId == null) return 'Önce NetWork. üzerinden bir işe başvurup teklifi kabul etmelisin.';
    final job = content.jobsById[jobId];
    if (job == null) return 'Çalıştığın iş ilanı bulunamadı.';
    final player = state.social.player;
    if (player.timeSlotsLeft < job.dailyBlocks) {
      return 'Bu vardiya için yeterli zaman bloğun yok (gereken ${job.dailyBlocks} blok).';
    }
    if (player.energy < job.energyCost) {
      return 'Bu vardiya için enerjin yetersiz (gereken ${job.energyCost}).';
    }
    final bankId = state.career.salaryBankId;
    final bank = bankId == null ? null : content.banksById[bankId];
    if (bankId == null || bank == null || !state.banking.hasAccount(bankId)) {
      return 'Maaşını alabilmek için önce bir bankada vadesiz hesap açıp İşim uygulamasından maaş hesabını seçmelisin.';
    }
    if (checkWorkplace && !isAtWorkplace(state, job)) {
      return 'Önce iş yerine gitmelisin (${job.workplaceName}).';
    }
    if (checkSchedule) {
      final now = state.time.minuteOfDay;
      final start = GameClock.formatMinuteOfDay(job.workStartMinute);
      if (now < job.workStartMinute) {
        return 'İş saatleri $start itibarıyla başlıyor; “Vardiyaya Bekle” ile $start’da otomatik başlatabilirsin.';
      }
      final lateMinutes = now - job.workStartMinute;
      if (lateMinutes > maxLateMinutes) {
        return 'Mesaiye en fazla $maxLateMinutes dakika (2 saat) geç başlayabilirsin; şu an $lateMinutes dakika geç kaldın.';
      }
    }
    return null;
  }

  /// Zam talebi için kalan bekleme günü (0 = talep edilebilir).
  static int raiseCooldownRemaining(GameState state) {
    final last = state.career.lastRaiseRequestDay;
    if (last < 0) return 0;
    final elapsed = state.currentDayNumber - last;
    return elapsed >= raiseCooldownDays ? 0 : raiseCooldownDays - elapsed;
  }

  /// Zam talebi reddedilme nedeni (kabul edilebilirse null).
  static String? raiseBlockReason(GameState state) {
    final career = state.career;
    if (career.employedJobId == null) return 'Şu an çalıştığın bir iş yok.';
    if (career.salaryRaiseBps >= raiseMaxBps) return 'Maaşın zaten ulaşılabilecek en yüksek seviyede.';
    final cooldown = raiseCooldownRemaining(state);
    if (cooldown > 0) return 'Yeni bir zam talebi için $cooldown gün beklemelisin.';
    if (career.shiftsWorked < raiseMinShifts) {
      return 'Zam talebi için en az $raiseMinShifts vardiya çalışmalısın (şu an ${career.shiftsWorked}).';
    }
    return null;
  }

  /// [fromAbsoluteMinute, toAbsoluteMinute] aralığında iş başlangıç saatini
  /// geçen günler için işe zamanında gelinmediyse azar olayını uygular.
  /// [beforeLat]/[beforeLon] verilirse [beforeUntilAbsoluteMinute] öncesindeki
  /// geçişlerde bu (eski) konum kullanılır; örn. varışı geç saatte tamamlanan
  /// bir yolculukta tam saatinde işte olunmadığını doğru değerlendirmek için.
  static void processAdvance({
    required GameState state,
    required GameContent content,
    required int fromAbsoluteMinute,
    required int toAbsoluteMinute,
    double? beforeLat,
    double? beforeLon,
    int? beforeUntilAbsoluteMinute,
  }) {
    if (toAbsoluteMinute <= fromAbsoluteMinute) return;
    final jobId = state.career.employedJobId;
    if (jobId == null) return;
    final job = content.jobsById[jobId];
    if (job == null) return;
    final firstDay = fromAbsoluteMinute ~/ GameClock.minutesPerDay;
    final lastDay = toAbsoluteMinute ~/ GameClock.minutesPerDay;
    for (var day = firstDay; day <= lastDay; day++) {
      final crossAbs = day * GameClock.minutesPerDay + job.workStartMinute;
      if (crossAbs <= fromAbsoluteMinute || crossAbs > toAbsoluteMinute) continue;
      if (state.career.lastLateDay == day) continue;
      if (isOnLeave(state, day)) continue;
      var lat = state.worldMap.lat;
      var lon = state.worldMap.lon;
      if (beforeLat != null && beforeLon != null && beforeUntilAbsoluteMinute != null && crossAbs < beforeUntilAbsoluteMinute) {
        lat = beforeLat;
        lon = beforeLon;
      }
      if (isAtWorkplace(state, job, lat: lat, lon: lon)) continue;
      // İşe zamanında gelmedi: azar işitir.
      state.career.lastLateDay = day;
      state.career.lateCount += 1;
      final player = state.social.player;
      player.morale = (player.morale - 4).clamp(0, 100);
      PhoneOps.pushNotification(
        state,
        appId: 'isim',
        title: 'İşe geç kaldın',
        body: '${job.employer}: ${job.title} vardiyasına zamanında gelmedin; azar işittin.',
      );
      pushMessage(
        state,
        maxInbox: content.balance.maxInbox,
        day: day + 1,
        category: 'genel',
        severity: 'warning',
        title: 'Azar işittin',
        body: '${job.employer} · ${job.title}: İşe zamanında gelmedin. '
            '${GameClock.formatMinuteOfDay(job.workStartMinute)} itibarıyla iş yerinde olmalısın. '
            'Haftalık izin gününü İşim uygulamasından değiştirebilirsin.',
        target: 'isim',
      );
    }
  }
}
