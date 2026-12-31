import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/core/game_exception.dart';
import 'package:is_simulasyonu/domain/commands/banking_commands.dart';
import 'package:is_simulasyonu/domain/commands/career_commands.dart';
import 'package:is_simulasyonu/domain/career/career_attendance.dart';
import 'package:is_simulasyonu/domain/content/content_models.dart';
import 'package:is_simulasyonu/domain/engine/career_engine.dart';
import 'package:is_simulasyonu/domain/engine/new_game_factory.dart';
import 'package:is_simulasyonu/domain/entities/finance.dart';
import 'package:is_simulasyonu/domain/entities/game_state.dart';
import 'package:is_simulasyonu/domain/finance/ledger.dart';
import 'package:is_simulasyonu/domain/health/sleep_math.dart';

import '../test_helpers.dart';

void main() {
  late GameContent content;
  setUpAll(() => content = loadTestContent());

  test('NetWork. profili, iş başvurusu, kabul ve maaş hesabı akışı', () {
    var state = NewGameFactory.create(content: content, seed: 42, individualStart: true);
    expect(state.career.employed, isFalse);
    final updated = CareerCommands.updateProfile(
      base: state,
      content: content,
      fullName: 'Deniz Yılmaz',
      headline: 'Satış adayı',
      about: 'Çalışkanım',
      education: 'Lise',
    ).state;
    expect(updated.career.fullName, 'Deniz Yılmaz');
    expect(updated.career.headline, 'Satış adayı');

    final applied = CareerCommands.applyJob(base: updated, content: content, jobId: 'job_market_cashier').state;
    expect(applied.career.applications, hasLength(1));
    expect(applied.career.applications.single.status, 'pending');

    // Ertesi gün deterministik değerlendirme kabul eder.
    final decided = runDays(content, applied, 1).state;
    expect(decided.career.applications.single.status, 'accepted');
    expect(decided.phone.notifications.any((n) => n.appId == 'network' && n.body.contains('kabul edildi')), isTrue);

    final accepted = CareerCommands.acceptJob(
      base: decided,
      content: content,
      applicationId: decided.career.applications.single.id,
    ).state;
    expect(accepted.career.employedJobId, 'job_market_cashier');
    expect(accepted.career.history.single.active, isTrue);

    // Vadesiz hesap/maaş hesabı yokken çalışma engellenir ve uyarı verir.
    expect(
      () => CareerCommands.workShift(base: accepted, content: content),
      throwsA(isA<GameException>()),
    );

    final withBank = BankingCommands.openDemandAccount(base: accepted, content: content, bankId: 'bank_emek').state;
    final withSalary = CareerCommands.setSalaryBank(base: withBank, content: content, bankId: 'bank_emek').state;
    final jobDef = content.job('job_market_cashier');
    final ready = withSalary.deepCopy();
    ready.worldMap.lat = jobDef.workplaceLat;
    ready.worldMap.lon = jobDef.workplaceLon;
    ready.time.absoluteGameMinutes = jobDef.workStartMinute;
    final worked = CareerCommands.workShift(base: ready, content: content).state;
    final wage = jobDef.dailyWageKurus;
    expect(worked.banking.demandOf('bank_emek'), wage);
    expect(worked.finance.balance(Accounts.salaryIncome), -wage);
    expect(worked.career.shiftsWorked, 1);
    expect(worked.career.experienceDays, 1);
    expect(worked.career.skillOf('iletisim'), 1);
    expect(worked.social.player.timeSlotsLeft, 3);
    expect(() => LedgerMath.assertBalanced(worked), returnsNormally);
  });

  test('şartları karşılamayan başvuru reddedilir ve gerekçe yazılır', () {
    final state = NewGameFactory.create(content: content, seed: 42, individualStart: true);
    final applied = CareerCommands.applyJob(base: state, content: content, jobId: 'job_software_developer').state;
    final decided = runDays(content, applied, 1).state;
    final app = decided.career.applications.single;
    expect(app.status, 'rejected');
    expect(app.note, contains('deneyim'));
    expect(
      () => CareerCommands.acceptJob(base: decided, content: content, applicationId: app.id),
      throwsA(isA<GameException>()),
    );
  });

  test('banka hesabı olmadan maaş hesabı seçilemez', () {
    final state = NewGameFactory.create(content: content, seed: 42, individualStart: true);
    expect(
      () => CareerCommands.setSalaryBank(base: state, content: content, bankId: 'bank_tarim'),
      throwsA(isA<GameException>()),
    );
  });

  test('iş yeri dışında, mesai öncesi ve 2 saatten fazla geç kalınca vardiya başlatılamaz; 2 saate kadar geç başlanabilir', () {
    final accepted = _employedCashier(content);
    final job = content.job('job_market_cashier');
    expect(job.shiftMinutes, 510);
    expect(job.shiftLabel, '8 saat 30 dk');
    final withBank = BankingCommands.openDemandAccount(base: accepted, content: content, bankId: 'bank_emek').state;
    final withSalary = CareerCommands.setSalaryBank(base: withBank, content: content, bankId: 'bank_emek').state;

    // Evdeyken (iş yeri dışında) çalışılamaz.
    final atHome = withSalary.deepCopy();
    atHome.time.absoluteGameMinutes = job.workStartMinute;
    expect(
      () => CareerCommands.workShift(base: atHome, content: content),
      throwsA(predicate((e) => e is GameException && e.message.contains('iş yerine'))),
    );

    final atWork = withSalary.deepCopy();
    atWork.worldMap.lat = job.workplaceLat;
    atWork.worldMap.lon = job.workplaceLon;

    // Mesai başlamadan doğrudan çalışılamaz; beklenebilir.
    atWork.time.absoluteGameMinutes = job.workStartMinute - 30;
    expect(
      () => CareerCommands.workShift(base: atWork, content: content),
      throwsA(predicate((e) => e is GameException && e.message.contains('İş saatleri'))),
    );
    final waiting = CareerCommands.waitForShift(base: atWork, content: content).state;
    expect(waiting.time.activeActionId, 'wait_shift');
    expect(waiting.time.timeMode, 'action');
    expect(waiting.time.actionRemainingGameSeconds, 30 * 60);

    // 1 saat geç kalmak engel değildir; vardiya iş bitişini aşsa da başlatılabilir.
    final oneHourLate = withSalary.deepCopy();
    oneHourLate.worldMap.lat = job.workplaceLat;
    oneHourLate.worldMap.lon = job.workplaceLon;
    oneHourLate.time.absoluteGameMinutes = job.workStartMinute + 60;
    final workedLate = CareerCommands.startWorkShift(base: oneHourLate, content: content).state;
    expect(workedLate.time.activeActionId, 'work_shift');
    expect(workedLate.time.actionRemainingGameSeconds, job.shiftMinutes * 60);

    // Tam 2 saat geç başlanabilir.
    final twoHoursLate = withSalary.deepCopy();
    twoHoursLate.worldMap.lat = job.workplaceLat;
    twoHoursLate.worldMap.lon = job.workplaceLon;
    twoHoursLate.time.absoluteGameMinutes = job.workStartMinute + CareerAttendance.maxLateMinutes;
    expect(CareerCommands.startWorkShift(base: twoHoursLate, content: content).state.time.activeActionId, 'work_shift');

    // 2 saatten fazla geç kalınca reddedilir.
    final tooLate = withSalary.deepCopy();
    tooLate.worldMap.lat = job.workplaceLat;
    tooLate.worldMap.lon = job.workplaceLon;
    tooLate.time.absoluteGameMinutes = job.workStartMinute + CareerAttendance.maxLateMinutes + 1;
    expect(
      () => CareerCommands.startWorkShift(base: tooLate, content: content),
      throwsA(predicate((e) => e is GameException && e.message.contains('2 saat'))),
    );

    // Mesai içinde ve iş yerinde çalışılabilir.
    atWork.time.absoluteGameMinutes = job.workStartMinute;
    final worked = CareerCommands.workShift(base: atWork, content: content).state;
    expect(worked.career.shiftsWorked, 1);
    expect(worked.time.minuteOfDay, job.workStartMinute + job.shiftMinutes);
  });

  test('işe zamanında gelmeyen azar işitir; haftalık izin gününde azar yok', () {
    final state = _employedCashier(content).deepCopy();
    final job = content.job('job_market_cashier');
    state.worldMap.lat = 40.99;
    state.worldMap.lon = 29.03; // ev
    final firstDay = state.time.dayIndex;
    final firstWeekday = state.clock.dateForUpcoming(firstDay).weekday;
    state.career.weeklyLeaveDay = firstWeekday == 7 ? 1 : 7;
    state.career.lastLateDay = -1;
    final moraleBefore = state.social.player.morale;

    CareerAttendance.processAdvance(
      state: state,
      content: content,
      fromAbsoluteMinute: firstDay * 1440 + job.workStartMinute - 1,
      toAbsoluteMinute: firstDay * 1440 + job.workStartMinute,
    );
    expect(state.career.lateCount, 1);
    expect(state.career.lastLateDay, firstDay);
    expect(state.social.player.morale, moraleBefore - 4);
    expect(state.inbox.any((m) => m.title == 'Azar işittin'), isTrue);
    expect(state.phone.notifications.any((n) => n.appId == 'isim' && n.title == 'İşe geç kaldın'), isTrue);

    // Aynı gün ikinci kez azar işitilmez.
    CareerAttendance.processAdvance(
      state: state,
      content: content,
      fromAbsoluteMinute: firstDay * 1440 + job.workStartMinute,
      toAbsoluteMinute: firstDay * 1440 + job.workStartMinute + 30,
    );
    expect(state.career.lateCount, 1);

    // Ertesi gün iş yerinde olunca azar yok.
    final day2 = firstDay + 1;
    state.worldMap.lat = job.workplaceLat;
    state.worldMap.lon = job.workplaceLon;
    final wd2 = state.clock.dateForUpcoming(day2).weekday;
    if (state.career.weeklyLeaveDay == wd2) state.career.weeklyLeaveDay = wd2 == 7 ? 1 : 7;
    CareerAttendance.processAdvance(
      state: state,
      content: content,
      fromAbsoluteMinute: day2 * 1440 + job.workStartMinute - 1,
      toAbsoluteMinute: day2 * 1440 + job.workStartMinute,
    );
    expect(state.career.lateCount, 1);

    // Haftalık izin gününde evde olunsa bile azar yok.
    final day3 = firstDay + 2;
    state.worldMap.lat = 40.99;
    state.worldMap.lon = 29.03;
    state.career.weeklyLeaveDay = state.clock.dateForUpcoming(day3).weekday;
    CareerAttendance.processAdvance(
      state: state,
      content: content,
      fromAbsoluteMinute: day3 * 1440 + job.workStartMinute - 1,
      toAbsoluteMinute: day3 * 1440 + job.workStartMinute,
    );
    expect(state.career.lateCount, 1);

    // Geç varış: yolculuk tamamlanınca iş yerine varılsa bile başlangıç saatinde
    // evde olunduysa azar işitilir.
    final day4 = firstDay + 3;
    state.career.lastLateDay = -1;
    state.worldMap.lat = job.workplaceLat;
    state.worldMap.lon = job.workplaceLon;
    if (state.career.weeklyLeaveDay == state.clock.dateForUpcoming(day4).weekday) {
      state.career.weeklyLeaveDay = state.clock.dateForUpcoming(day4).weekday == 7 ? 1 : 7;
    }
    CareerAttendance.processAdvance(
      state: state,
      content: content,
      fromAbsoluteMinute: day4 * 1440 + job.workStartMinute - 10,
      toAbsoluteMinute: day4 * 1440 + job.workStartMinute + 10,
      beforeLat: 40.99,
      beforeLon: 29.03,
      beforeUntilAbsoluteMinute: day4 * 1440 + job.workStartMinute + 10,
    );
    expect(state.career.lateCount, 2);
  });

  test('zam talebi beş vardiyadan sonra kabul edilir, cooldown uygulanır; izin günü seçilir', () {
    final base = _employedCashier(content).deepCopy();
    final notEnough = CareerCommands.requestRaise(base: base, content: content).state;
    expect(notEnough.career.salaryRaiseBps, 0);
    expect(notEnough.career.lastRaiseRequestDay, base.currentDayNumber);
    expect(
      () => CareerCommands.requestRaise(base: notEnough, content: content),
      throwsA(isA<GameException>()),
    );

    final veteran = _employedCashier(content).deepCopy();
    veteran.career.shiftsWorked = 5;
    final raised = CareerCommands.requestRaise(base: veteran, content: content).state;
    expect(raised.career.salaryRaiseBps, 1000);
    expect(raised.career.raiseRequests, 1);
    final job = content.job('job_market_cashier');
    expect(raised.career.totalEarnedKurus, 0);
    expect(job.dailyWageWithRaiseBps(raised.career.salaryRaiseBps), (job.monthlySalaryKurus * 11000 ~/ 10000) ~/ 30);
    expect(
      () => CareerCommands.requestRaise(base: raised, content: content),
      throwsA(isA<GameException>()),
    );

    final leaveSet = CareerCommands.setWeeklyLeaveDay(base: veteran, content: content, day: 3).state;
    expect(leaveSet.career.weeklyLeaveDay, 3);
    expect(
      () => CareerCommands.setWeeklyLeaveDay(base: veteran, content: content, day: 8),
      throwsA(isA<GameException>()),
    );
  });

  test('az uyku iş verimini ve vardiya ücretini düşürür', () {
    final accepted = _employedCashier(content);
    final job = content.job('job_market_cashier');
    expect(job.shiftMinutes, 510);
    expect(job.shiftLabel, '8 saat 30 dk');
    final withBank = BankingCommands.openDemandAccount(base: accepted, content: content, bankId: 'bank_emek').state;
    final withSalary = CareerCommands.setSalaryBank(base: withBank, content: content, bankId: 'bank_emek').state;
    final ready = withSalary.deepCopy();
    ready.worldMap.lat = job.workplaceLat;
    ready.worldMap.lon = job.workplaceLon;
    ready.time.absoluteGameMinutes = job.workStartMinute;
    ready.social.player.lastSleepMinutes = 210; // 3.5 saat: verim %50
    expect(SleepMath.efficiencyBpsFor(210), 5000);
    expect(SleepMath.efficiencyBpsFor(420), 10000);
    expect(SleepMath.efficiencyBpsFor(60), SleepMath.minEfficiencyBps);
    final worked = CareerCommands.workShift(base: ready, content: content).state;
    expect(worked.banking.demandOf('bank_emek'), job.dailyWageKurus ~/ 2);
    expect(worked.career.shiftsWorked, 1);
    expect(worked.career.experienceDays, 1);
    expect(() => LedgerMath.assertBalanced(worked), returnsNormally);
  });
  test('bazı işlerde ek mesai teklifi gelir; kabul edilince ek ücret ödenir, reddedilebilir', () {
    final base = _employedCashier(content).deepCopy();
    final job = content.job('job_market_cashier');
    expect(job.overtimeEligible, isTrue);
    expect(content.job('job_software_developer').overtimeEligible, isFalse);
    base.seed = 42;
    var offerDay = -1;
    for (var day = 2; day <= 20; day++) {
      CareerEngine.run(state: base, content: content, targetDay: day);
      if (base.career.overtimeOfferDay >= 0) {
        offerDay = base.career.overtimeOfferDay;
        break;
      }
    }
    expect(offerDay, greaterThanOrEqualTo(2));
    expect(base.career.overtimeOfferJobId, job.id);
    expect(base.career.overtimeOfferMinutes, anyOf(120, 180));
    expect(base.career.overtimeOfferPayKurus, greaterThan(0));
    expect(base.phone.notifications.any((n) => n.appId == 'isim' && n.title == 'Ek mesai teklifi'), isTrue);
    expect(base.inbox.any((m) => m.title == 'Ek mesai teklifi'), isTrue);
    base.day = offerDay;

    // İş yeri dışında kabul edilemez.
    expect(
      () => CareerCommands.acceptOvertime(base: base, content: content),
      throwsA(isA<GameException>()),
    );

    // Reddetmek teklifi temizler.
    final rejected = CareerCommands.rejectOvertime(base: base, content: content).state;
    expect(rejected.career.overtimeOfferDay, -1);
    expect(rejected.career.overtimeOfferJobId, isNull);

    // İş yerinde ve maaş hesabıyla kabul edilip tamamlanınca ek ücret yatar.
    var ready = BankingCommands.openDemandAccount(base: base, content: content, bankId: 'bank_emek').state;
    ready = CareerCommands.setSalaryBank(base: ready, content: content, bankId: 'bank_emek').state;
    ready.worldMap.lat = job.workplaceLat;
    ready.worldMap.lon = job.workplaceLon;
    final accepted = CareerCommands.acceptOvertime(base: ready, content: content).state;
    expect(accepted.career.overtimeAccepted, isTrue);
    expect(accepted.time.activeActionId, 'work_overtime');
    expect(accepted.time.actionRemainingGameSeconds, base.career.overtimeOfferMinutes * 60);
    final pay = base.career.overtimeOfferPayKurus;
    final done = CareerCommands.completeOvertime(base: accepted, content: content).state;
    expect(done.banking.demandOf('bank_emek'), pay);
    expect(done.finance.balance(Accounts.salaryIncome), -pay);
    expect(done.career.overtimeShiftsWorked, 1);
    expect(done.career.overtimeEarnedKurus, pay);
    expect(done.career.overtimeOfferDay, -1);
    expect(done.career.overtimeAccepted, isFalse);
    expect(() => LedgerMath.assertBalanced(done), returnsNormally);
    expect(
      () => CareerCommands.completeOvertime(base: done, content: content),
      throwsA(isA<GameException>()),
    );
  });

  test('ek mesai verilmeyen işte teklif oluşmaz', () {
    final base = _employedCashier(content).deepCopy();
    base.career.employedJobId = 'job_software_developer';
    final before = base.career.overtimeOfferDay;
    for (var day = 2; day <= 20; day++) {
      CareerEngine.run(state: base, content: content, targetDay: day);
    }
    expect(base.career.overtimeOfferDay, before);
    expect(base.career.overtimeOfferDay, -1);
  });

  test('yeni oyunda girilen ad soyad ve doğum tarihi sabit kalır; ad soyad sonradan değiştirilemez', () {
    final state = NewGameFactory.create(
      content: content,
      seed: 42,
      individualStart: true,
      firstName: 'Deniz',
      lastName: 'Yılmaz',
      birthDate: '1992-03-15',
    );
    expect(state.social.player.fullName, 'Deniz Yılmaz');
    expect(state.social.player.name, 'Deniz Yılmaz');
    expect(state.career.fullName, 'Deniz Yılmaz');
    expect(state.social.player.birthDate, '1992-03-15');
    expect(state.social.player.birthDateLabel, '15 Mart 1992');
    expect(state.social.player.ageAt(DateTime.utc(2026, 1, 1)), 33);
    expect(state.social.player.hasIdentity, isTrue);
    expect(
      () => CareerCommands.updateProfile(
        base: state,
        content: content,
        fullName: 'Başka İsim',
        headline: '',
        about: '',
        education: '',
      ),
      throwsA(isA<GameException>()),
    );
    final updated = CareerCommands.updateProfile(
      base: state,
      content: content,
      fullName: 'Deniz Yılmaz',
      headline: 'Satış',
      about: '',
      education: '',
    ).state;
    expect(updated.career.fullName, 'Deniz Yılmaz');
    expect(updated.social.player.fullName, 'Deniz Yılmaz');
    expect(updated.social.player.birthDate, '1992-03-15');
    expect(updated.career.headline, 'Satış');
  });

}

GameState _employedCashier(GameContent content) {
  var state = NewGameFactory.create(content: content, seed: 42, individualStart: true);
  final applied = CareerCommands.applyJob(base: state, content: content, jobId: 'job_market_cashier').state;
  final decided = runDays(content, applied, 1).state;
  state = CareerCommands.acceptJob(
    base: decided,
    content: content,
    applicationId: decided.career.applications.single.id,
  ).state;
  return state;
}

