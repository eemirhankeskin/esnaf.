import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/core/game_exception.dart';
import 'package:is_simulasyonu/domain/commands/banking_commands.dart';
import 'package:is_simulasyonu/domain/commands/career_commands.dart';
import 'package:is_simulasyonu/domain/content/content_models.dart';
import 'package:is_simulasyonu/domain/engine/new_game_factory.dart';
import 'package:is_simulasyonu/domain/entities/finance.dart';
import 'package:is_simulasyonu/domain/finance/ledger.dart';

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
    final worked = CareerCommands.workShift(base: withSalary, content: content).state;
    final wage = content.job('job_market_cashier').dailyWageKurus;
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
}
