import 'dart:math' as math;

import '../../core/game_exception.dart';
import '../../core/game_clock.dart';
import '../../core/money.dart';
import '../career/career_attendance.dart';
import '../career/career_rules.dart';
import '../content/content_models.dart';
import '../entities/career.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../finance/banking_ops.dart';
import '../finance/ledger.dart';
import '../health/sleep_math.dart';
import 'command_outcome.dart';

/// NetWork. kariyer komutları: profil, başvuru, iş kabulü, maaş hesabı ve vardiya.
abstract final class CareerCommands {
  static CommandOutcome updateProfile({
    required GameState base,
    required GameContent content,
    required String fullName,
    required String headline,
    required String about,
    required String education,
  }) {
    final name = fullName.trim();
    if (name.isEmpty) throw const GameException('Ad soyad boş olamaz.');
    if (name.length > 60 || headline.length > 90 || about.length > 500 || education.length > 120) {
      throw const GameException('Profil alanlarından biri çok uzun.');
    }
    if (base.social.player.hasIdentity && name != base.career.fullName.trim()) {
      throw const GameException('Ad soyad oyun başında belirlenir ve sonradan değiştirilemez.');
    }
    final state = nextRevisionState(base);
    final c = state.career;
    if (!base.social.player.hasIdentity) c.fullName = name;
    c.headline = headline.trim();
    c.about = about.trim();
    c.education = education.trim();
    LedgerMath.assertBalanced(state);
    return CommandOutcome(state: state, journal: const [], message: 'Profil güncellendi.');
  }

  static CommandOutcome applyJob({
    required GameState base,
    required GameContent content,
    required String jobId,
  }) {
    final job = content.jobsById[jobId];
    if (job == null) throw const GameException('İş ilanı bulunamadı.');
    if (base.career.employedJobId == jobId) throw const GameException('Bu işte zaten çalışıyorsun.');
    if (base.career.applications.any((a) => a.jobId == jobId && a.status == 'pending')) {
      throw const GameException('Bu ilana zaten bekleyen bir başvurun var.');
    }
    if (base.career.applications.any((a) => a.jobId == jobId && a.status == 'accepted')) {
      throw const GameException('Bu ilandan kabul edilmiş bir teklifin var; önce onu değerlendir.');
    }
    final state = nextRevisionState(base);
    final day = state.currentDayNumber;
    state.career.applications.add(
      JobApplication(
        id: state.allocateId('app'),
        jobId: jobId,
        day: day,
        decisionDay: day,
      ),
    );
    state.career.applications.removeRange(0, math.max(0, state.career.applications.length - 40));
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: const [],
      message: '${job.title} ilanına başvuruldu. Değerlendirme yarın sonuçlanacak.',
    );
  }

  static CommandOutcome withdrawApplication({
    required GameState base,
    required GameContent content,
    required String applicationId,
  }) {
    final app = base.career.applications.where((a) => a.id == applicationId).firstOrNull;
    if (app == null) throw const GameException('Başvuru bulunamadı.');
    if (app.status != 'pending' && app.status != 'accepted') {
      throw const GameException('Bu başvuru artık geri çekilemez.');
    }
    final state = nextRevisionState(base);
    final updated = state.career.applications.firstWhere((a) => a.id == applicationId);
    updated.status = 'withdrawn';
    LedgerMath.assertBalanced(state);
    return CommandOutcome(state: state, journal: const [], message: 'Başvuru geri çekildi.');
  }

  static CommandOutcome acceptJob({
    required GameState base,
    required GameContent content,
    required String applicationId,
  }) {
    final app = base.career.applications.where((a) => a.id == applicationId).firstOrNull;
    if (app == null) throw const GameException('Başvuru bulunamadı.');
    if (app.status != 'accepted') throw const GameException('Bu başvuru kabul edilmiş bir teklif değil.');
    final job = content.jobsById[app.jobId];
    if (job == null) throw const GameException('İş ilanı bulunamadı.');
    final state = nextRevisionState(base);
    final day = state.currentDayNumber;
    for (final h in state.career.history) {
      if (h.active) {
        h.active = false;
        h.endDay = day;
      }
    }
    state.career.employedJobId = job.id;
    state.career.employedSinceDay = day;
    state.career.salaryRaiseBps = 0;
    state.career.lastRaiseRequestDay = -1;
    state.career.lastLateDay = -1;
    state.career.history.add(
      WorkHistoryEntry(
        id: state.allocateId('work'),
        jobId: job.id,
        title: job.title,
        employer: job.employer,
        startDay: day,
        active: true,
      ),
    );
    if (state.career.headline.isEmpty) {
      state.career.headline = '${job.title} · ${job.employer}';
    }
    state.career.applications.removeWhere((a) => a.id == applicationId);
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: const [],
      message: '${job.title} işine başladın. Hayırlı olsun!',
    );
  }

  static CommandOutcome quitJob({
    required GameState base,
    required GameContent content,
  }) {
    if (!base.career.employed) throw const GameException('Şu an çalıştığın bir iş yok.');
    final state = nextRevisionState(base);
    final day = state.currentDayNumber;
    for (final h in state.career.history) {
      if (h.active) {
        h.active = false;
        h.endDay = day;
      }
    }
    state.career.employedJobId = null;
    state.career.employedSinceDay = 0;
    LedgerMath.assertBalanced(state);
    return CommandOutcome(state: state, journal: const [], message: 'İşten ayrıldın.');
  }

  static CommandOutcome setSalaryBank({
    required GameState base,
    required GameContent content,
    required String bankId,
  }) {
    final bank = content.banksById[bankId];
    if (bank == null) throw const GameException('Banka bulunamadı.');
    if (!base.banking.hasAccount(bankId)) {
      throw GameException('${bank.name} vadesiz hesabın yok. Önce banka uygulamasından vadesiz hesap açmalısın.');
    }
    final state = nextRevisionState(base);
    state.career.salaryBankId = bankId;
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: const [],
      message: 'Maaş hesabı ${bank.name} vadesiz hesabına bağlandı.',
    );
  }

  static void _validateWorkShift(
    GameState base,
    GameContent content, {
    bool checkSchedule = true,
    bool checkWorkplace = true,
  }) {
    final reason = CareerAttendance.shiftBlockReason(
      base,
      content,
      checkSchedule: checkSchedule,
      checkWorkplace: checkWorkplace,
    );
    if (reason != null) throw GameException(reason);
  }

  /// Zam talebi gönderir. En az 5 vardiya çalışmış ve son talepten 30 gün
  /// geçmişse maaş %10 artar; aksi halde gerekçeli reddedilir. Sonuç her iki
  /// durumda da kaydedilir (bekleme süresi başlar).
  static CommandOutcome requestRaise({
    required GameState base,
    required GameContent content,
  }) {
    final jobId = base.career.employedJobId;
    if (jobId == null) throw const GameException('Şu an çalıştığın bir iş yok.');
    final job = content.jobsById[jobId];
    if (job == null) throw const GameException('Çalıştığın iş ilanı bulunamadı.');
    if (base.career.salaryRaiseBps >= CareerAttendance.raiseMaxBps) {
      throw const GameException('Maaşın zaten ulaşılabilecek en yüksek seviyede.');
    }
    final cooldown = CareerAttendance.raiseCooldownRemaining(base);
    if (cooldown > 0) {
      throw GameException('Yeni bir zam talebi için $cooldown gün beklemelisin.');
    }
    final state = nextRevisionState(base);
    final day = state.currentDayNumber;
    state.career.lastRaiseRequestDay = day;
    state.career.raiseRequests += 1;
    String message;
    if (state.career.shiftsWorked < CareerAttendance.raiseMinShifts) {
      message = 'Zam talebin reddedildi: en az ${CareerAttendance.raiseMinShifts} vardiya çalışmalısın '
          '(şu an ${state.career.shiftsWorked}).';
    } else {
      state.career.salaryRaiseBps = (state.career.salaryRaiseBps + CareerAttendance.raiseStepBps).clamp(0, CareerAttendance.raiseMaxBps);
      final pct = CareerAttendance.raiseStepBps ~/ 100;
      message = 'Zam talebin kabul edildi: maaşın %$pct arttı '
          '(${formatMoney(job.monthlySalaryWithRaiseBps(state.career.salaryRaiseBps), whole: true)} / ay).';
    }
    LedgerMath.assertBalanced(state);
    return CommandOutcome(state: state, journal: const [], message: message);
  }

  /// Haftalık izin gününü ayarlar (1 = Pazartesi ... 7 = Pazar).
  static CommandOutcome setWeeklyLeaveDay({
    required GameState base,
    required GameContent content,
    required int day,
  }) {
    if (day < 1 || day > 7) throw const GameException('Haftalık izin günü geçersiz.');
    final state = nextRevisionState(base);
    state.career.weeklyLeaveDay = day;
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: const [],
      message: 'Haftalık izin günü ${GameClock.weekdayNames[day - 1]} olarak ayarlandı.',
    );
  }

  /// Vardiyayı 60× eylem olarak başlatır (blok/enerji rezerve edilmez, süre
  /// bitince [completeWorkShift] uygulanır).
  static CommandOutcome startWorkShift({
    required GameState base,
    required GameContent content,
  }) {
    _validateWorkShift(base, content);
    if (base.time.isAction) throw const GameException('Zaten bir eylem sürüyor.');
    final job = content.jobsById[base.career.employedJobId]!;
    final state = nextRevisionState(base);
    state.time.beginAction(
      id: 'work_shift',
      label: 'Vardiyada çalışıyorsun',
      durationGameSeconds: job.shiftMinutes * 60,
    );
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: const [],
      message: '${job.title} vardiyası başladı; süre bitince ücret hesabına yatacak.',
    );
  }

  /// Vardiya saatini bekler: iş yerindeyken mesai başlangıcına kalan süre
  /// boyunca `wait_shift` eylemi başlatır. Eylem bitince controller vardiyayı
  /// otomatik başlatır.
  static CommandOutcome waitForShift({
    required GameState base,
    required GameContent content,
  }) {
    final jobId = base.career.employedJobId;
    if (jobId == null) throw const GameException('Önce NetWork. üzerinden bir işe başvurup teklifi kabul etmelisin.');
    final job = content.jobsById[jobId];
    if (job == null) throw const GameException('Çalıştığın iş ilanı bulunamadı.');
    if (base.time.isAction) throw const GameException('Zaten bir eylem sürüyor.');
    final now = base.time.minuteOfDay;
    if (now >= job.workStartMinute) {
      throw const GameException('Mesai saati başladı; vardiyayı doğrudan başlatabilirsin.');
    }
    final reason = CareerAttendance.shiftBlockReason(base, content, checkSchedule: false);
    if (reason != null) throw GameException(reason);
    final job2 = content.jobsById[jobId]!;
    final waitMinutes = job2.workStartMinute - now;
    final state = nextRevisionState(base);
    state.time.beginAction(
      id: 'wait_shift',
      label: 'Vardiya saati bekleniyor',
      durationGameSeconds: waitMinutes * 60,
    );
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: const [],
      message: 'Vardiya saati bekleniyor; ${GameClock.formatMinuteOfDay(job2.workStartMinute)}’da otomatik başlayacak.',
    );
  }

  /// Eylem süresi dolan vardiyanın ücretini ve etkilerini uygular. Saati
  /// ilerletmez (saat eylem sırasında zaten aktı).
  static CommandOutcome completeWorkShift({
    required GameState base,
    required GameContent content,
  }) {
    return _workShiftOutcome(base: base, content: content, advanceClock: false, checkSchedule: false, checkWorkplace: false);
  }

  static CommandOutcome workShift({
    required GameState base,
    required GameContent content,
  }) {
    return _workShiftOutcome(base: base, content: content, advanceClock: true);
  }

  static CommandOutcome _workShiftOutcome({
    required GameState base,
    required GameContent content,
    required bool advanceClock,
    bool checkSchedule = true,
    bool checkWorkplace = true,
  }) {
    _validateWorkShift(base, content, checkSchedule: checkSchedule, checkWorkplace: checkWorkplace);
    final job = content.jobsById[base.career.employedJobId]!;
    final bankId = base.career.salaryBankId!;
    final bank = content.banksById[bankId]!;
    final state = nextRevisionState(base);
    final day = state.currentDayNumber;
    // Az uyku iş verimini ve dolayısıyla vardiya ücretini düşürür.
    final efficiencyBps = SleepMath.efficiencyBpsFor(base.social.player.lastSleepMinutes);
    final fullWage = job.dailyWageWithRaiseBps(base.career.salaryRaiseBps);
    final wage = (fullWage * efficiencyBps) ~/ 10000;
    final ledger = LedgerWriter(
      state,
      txDay: day,
      maxRecentTransactions: content.balance.maxRecentTransactions,
    );
    ledger.post('salary_payment', '${job.employer} maaş ödemesi (${job.title})', (tx) {
      tx.debit(Accounts.cash, wage);
      tx.credit(Accounts.salaryIncome, wage);
    });
    BankingOps.creditDemand(state, bankId, wage);
    state.career.experienceDays += 1;
    state.career.skills[job.skillKey] = (state.career.skillOf(job.skillKey) + 1).clamp(0, 100);
    state.career.shiftsWorked += 1;
    state.career.totalEarnedKurus += wage;
    final p = state.social.player;
    p.timeSlotsLeft -= job.dailyBlocks;
    if (advanceClock) state.time.advanceMinutes(job.shiftMinutes);
    p.energy = (p.energy - job.energyCost).clamp(0, 100);
    p.morale = (p.morale + 1).clamp(0, 100);
    LedgerMath.assertBalanced(state);
    final efficiencyPct = efficiencyBps ~/ 100;
    return CommandOutcome(
      state: state,
      journal: List.unmodifiable(ledger.journal),
      message: '${job.title} vardiyası tamamlandı: ${formatMoney(wage, whole: true)} ${bank.name} hesabına yatırıldı.'
          '${efficiencyBps < 10000 ? ' (uyku verimi %$efficiencyPct)' : ''}',
    );
  }

  /// Ek mesai teklifini kabul eder ve 60× ek mesai eylemini başlatır.
  static CommandOutcome acceptOvertime({
    required GameState base,
    required GameContent content,
  }) {
    final reason = CareerAttendance.overtimeBlockReason(base, content);
    if (reason != null) throw GameException(reason);
    final job = content.jobsById[base.career.employedJobId]!;
    final state = nextRevisionState(base);
    state.career.overtimeAccepted = true;
    state.time.beginAction(
      id: 'work_overtime',
      label: 'Ek mesai yapıyorsun',
      durationGameSeconds: state.career.overtimeOfferMinutes * 60,
    );
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: const [],
      message: '${job.title} ek mesaisi başladı (${state.career.overtimeOfferMinutes} dk); süre bitince ek ücret hesabına yatacak.',
    );
  }

  /// Ek mesai teklifini reddeder.
  static CommandOutcome rejectOvertime({
    required GameState base,
    required GameContent content,
  }) {
    final career = base.career;
    if (career.overtimeOfferDay < 0 || career.overtimeAccepted) {
      throw const GameException('Reddedilecek bir ek mesai teklifi yok.');
    }
    final state = nextRevisionState(base);
    CareerAttendance.clearOvertimeOffer(state);
    LedgerMath.assertBalanced(state);
    return CommandOutcome(state: state, journal: const [], message: 'Ek mesai teklifi reddedildi.');
  }

  /// Ek mesai eylemi tamamlanınca ek ücreti öder ve kaydı kapatır.
  static CommandOutcome completeOvertime({
    required GameState base,
    required GameContent content,
  }) {
    if (!base.career.overtimeAccepted) throw const GameException('Kabul edilmiş ek mesai yok.');
    final jobId = base.career.overtimeOfferJobId ?? base.career.employedJobId;
    final job = jobId == null ? null : content.jobsById[jobId];
    if (job == null) throw const GameException('Ek mesai yapılan iş bulunamadı.');
    final bankId = base.career.salaryBankId;
    final bank = bankId == null ? null : content.banksById[bankId];
    if (bankId == null || bank == null || !base.banking.hasAccount(bankId)) {
      throw const GameException('Ek mesai ücreti için maaş hesabı bulunamadı.');
    }
    final minutes = base.career.overtimeOfferMinutes;
    final pay = base.career.overtimeOfferPayKurus;
    if (minutes <= 0 || pay <= 0) throw const GameException('Ek mesai bilgisi eksik.');
    final state = nextRevisionState(base);
    final ledger = LedgerWriter(
      state,
      txDay: state.currentDayNumber,
      maxRecentTransactions: content.balance.maxRecentTransactions,
    );
    ledger.post('overtime_payment', '${job.employer} ek mesai ödemesi', (tx) {
      tx.debit(Accounts.cash, pay);
      tx.credit(Accounts.salaryIncome, pay);
    });
    BankingOps.creditDemand(state, bankId, pay);
    state.career.overtimeShiftsWorked += 1;
    state.career.overtimeEarnedKurus += pay;
    state.career.experienceDays += 1;
    state.career.skills[job.skillKey] = (state.career.skillOf(job.skillKey) + 1).clamp(0, 100);
    final p = state.social.player;
    p.energy = (p.energy - CareerAttendance.overtimeEnergyCost).clamp(0, 100);
    CareerAttendance.clearOvertimeOffer(state);
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: List.unmodifiable(ledger.journal),
      message: '${job.title} ek mesaisi tamamlandı ($minutes dk): ${formatMoney(pay, whole: true)} ${bank.name} hesabına yatırıldı.',
    );
  }

  static String suitabilityLabel(JobDef job, CareerState career) {
    if (CareerRules.meets(job, career)) return 'Şartları karşılıyorsun';
    return CareerRules.rejectionReason(job, career);
  }
}
