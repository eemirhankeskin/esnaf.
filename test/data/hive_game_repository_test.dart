import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:is_simulasyonu/data/save/hive_game_repository.dart';
import 'package:is_simulasyonu/data/save/save_codec.dart';
import 'package:is_simulasyonu/domain/commands/market_commands.dart';
import 'package:is_simulasyonu/domain/content/content_models.dart';
import 'package:is_simulasyonu/domain/engine/daily_simulation.dart';
import 'package:is_simulasyonu/domain/finance/ledger.dart';
import 'package:is_simulasyonu/domain/repositories/game_repositories.dart';

import '../test_helpers.dart';

void main() {
  late GameContent content;
  late Directory tempDir;
  late HiveGameRepository repo;

  setUpAll(() => content = loadTestContent());

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('is_sim_repo_test_');
    Hive.init(tempDir.path);
    repo = HiveGameRepository();
    await repo.open();
    SaveCodec.resetMigrations();
  });

  tearDown(() async {
    SaveCodec.resetMigrations();
    await Hive.close();
    if (await tempDir.exists()) {
      try {
        await tempDir.delete(recursive: true);
      } catch (_) {
        // Windows'ta dosya kilidi gecikmeli kapanabilir; geçici klasör temizliği kritik değildir.
      }
    }
  });

  test('yeni yama oluşturma, listeleme, yükleme ve commit', () async {
    final start = fundedTestGame(content);
    final created = await repo.createSlot(slotId: 1, name: 'İlk Kayıt', initialState: start);
    expect(created.state.day, 0);
    expect(created.name, 'İlk Kayıt');
    expect(created.recoveredFromBackup, isFalse);

    final slots = await repo.listSlots();
    expect(slots.length, 1);
    expect(slots.single.slotId, 1);
    expect(slots.single.name, 'İlk Kayıt');
    expect(slots.single.day, 0);
    expect(slots.single.cashKurus, 15000000);
    expect(await repo.lastSlotId(), 1);

    // Aynı yuva tekrar oluşturulamaz.
    expect(
      () => repo.createSlot(slotId: 1, name: 'Kopya', initialState: start),
      throwsA(isA<SaveException>()),
    );

    final ordered = MarketCommands.quickOrder(base: start, content: content);
    final advanced = DailySimulation.advance(base: ordered.state, content: content, newRevision: ordered.state.revision + 1);
    await repo.commitSlot(slotId: 1, name: 'İlk Kayıt', state: advanced.state, journal: advanced.journal);

    final loaded = await repo.loadSlot(1);
    expect(loaded.recoveredFromBackup, isFalse);
    expect(loaded.state.revision, 2);
    expect(loaded.state.day, 1);
    expect(loaded.state.toJson(), advanced.state.toJson());
    final slotsAfter = await repo.listSlots();
    expect(slotsAfter.single.day, 1);
    expect(slotsAfter.single.revision, 2);
    expect(slotsAfter.single.cashKurus, advanced.state.finance.balance('asset.cash'));

    // Journal kaydı yazılmış olmalı.
    final box = Hive.box<String>('slot_1');
    expect(box.get('journal_2'), isNotNull);
  });

  test('aynı revizyon iki kez commit edilmez (idempotent)', () async {
    final start = fundedTestGame(content);
    await repo.createSlot(slotId: 2, name: 'Tekrar Testi', initialState: start);
    final ordered = MarketCommands.quickOrder(base: start, content: content);
    await repo.commitSlot(slotId: 2, name: 'Tekrar Testi', state: ordered.state, journal: ordered.journal);
    final headAfterFirst = Hive.box<String>('slot_2').get('head');

    await repo.commitSlot(slotId: 2, name: 'Tekrar Testi', state: ordered.state, journal: ordered.journal);
    expect(Hive.box<String>('slot_2').get('head'), headAfterFirst);

    final loaded = await repo.loadSlot(2);
    expect(loaded.state.revision, 1);
    expect(loaded.state.orders.length, ordered.state.orders.length);
  });

  test('bozuk head yedekten kurtarılır ve onarılır', () async {
    final start = fundedTestGame(content);
    await repo.createSlot(slotId: 1, name: 'Kurtarma', initialState: start);

    // Revizyon 1
    final first = MarketCommands.quickOrder(base: start, content: content);
    await repo.commitSlot(slotId: 1, name: 'Kurtarma', state: first.state, journal: first.journal);
    // Revizyon 2 (backup artık revizyon 1'dir)
    final second = DailySimulation.advance(base: first.state, content: content, newRevision: first.state.revision + 1);
    await repo.commitSlot(slotId: 1, name: 'Kurtarma', state: second.state, journal: second.journal);

    final box = Hive.box<String>('slot_1');
    final goodHead = box.get('head')!;
    box.put('head', 'bozuk-json');

    final recovered = await repo.loadSlot(1);
    expect(recovered.recoveredFromBackup, isTrue);
    expect(recovered.state.revision, 1);
    expect(recovered.state.day, 0);
    expect(recovered.state.orders.length, first.state.orders.length);
    expect(box.get('head'), isNot('bozuk-json'));

    // Head onarıldığı için ikinci yükleme normal olmalı.
    final again = await repo.loadSlot(1);
    expect(again.recoveredFromBackup, isFalse);
    expect(again.state.revision, 1);
    expect(box.get('head'), isNot(goodHead)); // onarılan head, eski bozuk revizyon 2 değil
  });

  test('başlık kurcalanırsa kontrol toplamı reddedilir', () async {
    final start = fundedTestGame(content);
    await repo.createSlot(slotId: 3, name: 'Bütünlük', initialState: start);
    final box = Hive.box<String>('slot_3');
    final raw = jsonDecode(box.get('head')!) as Map<String, dynamic>;
    final state = Map<String, dynamic>.from(raw['state'] as Map);
    (state['finance'] as Map)['creditScore'] = 1000;
    raw['state'] = state;
    await box.put('head', jsonEncode(raw));

    await expectLater(repo.loadSlot(3), throwsA(isA<SaveException>()));
    expect(() => SaveCodec.decodeHead(box.get('head')!), throwsA(isA<SaveException>()));
  });

  test('ileri sürüm kaydı açılmaz; eski v1 kaydı v26e migrate edilir', () {
    final futureHead = jsonEncode({'formatVersion': 999, 'revision': 0, 'state': <String, dynamic>{}});
    expect(() => SaveCodec.decodeHead(futureHead), throwsA(isA<SaveException>()));

    // Format 0 için migrasyon yoktur.
    final current = fundedTestGame(content).toJson();
    final zeroHead = jsonEncode({
      'formatVersion': 0,
      'revision': 0,
      'checksum': SaveCodec.checksumOf(current),
      'state': current,
    });
    expect(() => SaveCodec.decodeHead(zeroHead), throwsA(isA<SaveException>()));

    // v1 kaydı: banking alanı yok, eski banka kimlikleri, 0–1000 kredi notu.
    final v1 = fundedTestGame(content).toJson();
    v1['stateVersion'] = 1;
    final fin = Map<String, dynamic>.from(v1['finance'] as Map);
    fin['creditScore'] = 650;
    final accounts = Map<String, dynamic>.from(fin['accounts'] as Map);
    accounts.remove('asset.posReceivable');
    accounts.remove('expense.posCommission');
    accounts.remove('expense.bankFees');
    accounts.remove('asset.rentDeposit');
    accounts.remove('asset.property');
    accounts.remove('expense.contractPenalty');
    accounts.remove('liability.bakeryPayable');
    fin['accounts'] = accounts;
    fin.remove('overduePayableDays');
    fin.remove('distressDays');
    fin.remove('bankrupt');
    final baseline = Map<String, dynamic>.from(fin['reportPnlBaseline'] as Map);
    baseline.remove('expense.posCommission');
    baseline.remove('expense.bankFees');
    baseline.remove('expense.contractPenalty');
    fin['reportPnlBaseline'] = baseline;
    fin['loans'] = [
      {
        'id': 'loan_00001', 'bankId': 'bank_guven', 'principalKurus': 1000000, 'annualRateBps': 4800,
        'termMonths': 12, 'installmentKurus': 100000, 'outstandingPrincipalKurus': 1000000,
        'remainingInstallments': 12, 'nextDueDay': 30, 'overduePenaltyKurus': 0, 'wasLate': false, 'lateCount': 0,
      }
    ];
    fin['deposits'] = [
      {
        'id': 'dep_00001', 'bankId': 'bank_halk', 'principalKurus': 500000, 'annualRateBps': 3500,
        'openDay': 1, 'maturityDay': 31, 'accruedInterestKurus': 0,
      }
    ];
    v1['finance'] = fin;
    v1.remove('banking');
    final v1Contracts = Map<String, dynamic>.from(v1['contracts'] as Map);
    v1Contracts.remove('favorites');
    v1Contracts.remove('negotiatedRents');
    final v1ContractList = (v1Contracts['contracts'] as List).map((raw) {
      final c = Map<String, dynamic>.from(raw as Map);
      c.remove('breachDays');
      return c;
    }).toList();
    v1Contracts['contracts'] = v1ContractList;
    v1['contracts'] = v1Contracts;
    final v1Store = Map<String, dynamic>.from(v1['store'] as Map);
    v1Store.remove('propertyId');
    v1Store.remove('owned');
    v1['store'] = v1Store;
    final v1Head = jsonEncode({
      'formatVersion': 1,
      'revision': 0,
      'checksum': SaveCodec.checksumOf(v1),
      'state': v1,
    });

    final migrated = SaveCodec.decodeHead(v1Head);
    expect(migrated.toJson()['stateVersion'], 26);
    expect(migrated.secondOfDay, 9 * 3600);
    expect(migrated.worldMap.currentBuildingId, 'store');
    expect(migrated.worldMap.ownedBuildingIds, isEmpty);
    expect(migrated.phone.photos, isEmpty);
    expect(migrated.finance.accounts['income.dividend'], 0);
    expect(migrated.finance.accounts['income.rent'], 0);
    expect(migrated.finance.accounts['income.adRevenue'], 0);
    expect(migrated.finance.accounts['asset.vehicles'], 0);
    expect(migrated.tube.totalAdsWatched, 0);
    expect(migrated.vehicles.vehicles, isEmpty);
    expect(migrated.finance.reportPnlBaseline['income.rent'], 0);
    expect(migrated.contracts.ownListings, isEmpty);
    expect(migrated.portfolio.holdings, isEmpty);
    expect(migrated.finance.accounts['asset.investments'], 0);
    expect(migrated.finance.accounts['income.investmentGain'], 0);
    expect(migrated.finance.accounts['expense.investmentLoss'], 0);
    expect(migrated.phone.wallpaperId, 'lavanta');
    expect(migrated.phone.notes, isEmpty);
    expect(migrated.phone.notifications, isEmpty);
    expect(migrated.phone.calls, isEmpty);
    expect(migrated.finance.accounts['equity.drawings'], 0);
    expect(migrated.contracts.favorites, isEmpty);
    expect(migrated.contracts.negotiatedRents, isEmpty);
    expect(migrated.contracts.activeLease!.breachDays, 0);
    expect(migrated.finance.accounts['liability.bakeryPayable'], 0);
    expect(migrated.finance.overduePayableDays, 0);
    expect(migrated.finance.distressDays, 0);
    expect(migrated.finance.bankrupt, isFalse);
    expect(migrated.social.player.timeSlotsLeft, 4);
    expect(migrated.social.messages, isEmpty);
    expect(migrated.finance.accounts['asset.rentDeposit'], 0);
    expect(migrated.finance.accounts['asset.property'], 0);
    expect(migrated.finance.accounts['expense.contractPenalty'], 0);
    expect(migrated.store.propertyId, 'prop_merkez');
    expect(migrated.store.owned, isFalse);
    expect(migrated.contracts.activeLease, isNotNull);
    expect(migrated.contracts.activeLease!.monthlyRentKurus, 3000000);
    expect(migrated.contracts.activeLease!.kind, 'kira');
    expect(migrated.finance.creditScore, 1235, reason: '650 / 1000 → 1235 / 1900');
    expect(migrated.finance.loans.single.bankId, 'bank_tarim');
    expect(migrated.finance.deposits.single.bankId, 'bank_emek');
    expect(migrated.finance.accounts.containsKey('asset.posReceivable'), isTrue);
    expect(migrated.finance.accounts.containsKey('expense.posCommission'), isTrue);
    expect(migrated.finance.accounts['expense.bankFees'], 0);
    expect(migrated.banking.hasAccount('bank_tarim'), isFalse);
    expect(migrated.banking.relationships.keys, containsAll(['bank_tarim', 'bank_netpara', 'bank_emek']));
    expect(migrated.banking.posBankId, isNull);
    expect(() => LedgerMath.assertBalanced(migrated), returnsNormally);
  });

  test('v13 kaydı v26e migrate edilir: kira/reklam/maaş geliri, ilan teklifleri, Tube ve araçlar eklenir', () {
    final v13 = fundedTestGame(content).toJson();
    v13['stateVersion'] = 13;
    final fin = Map<String, dynamic>.from(v13['finance'] as Map);
    final accounts = Map<String, dynamic>.from(fin['accounts'] as Map);
    accounts.remove('income.rent');
    fin['accounts'] = accounts;
    final baseline = Map<String, dynamic>.from(fin['reportPnlBaseline'] as Map);
    baseline.remove('income.rent');
    fin['reportPnlBaseline'] = baseline;
    v13['finance'] = fin;
    final contracts = Map<String, dynamic>.from(v13['contracts'] as Map);
    contracts['ownListings'] = [
      {
        'id': 'ownlisting_00001',
        'propertyId': 'prop_merkez',
        'kind': 'kira',
        'priceKurus': 2500000,
        'day': 5,
        'active': true,
      }
    ];
    v13['contracts'] = contracts;

    final head = jsonEncode({
      'formatVersion': 13,
      'revision': 0,
      'checksum': SaveCodec.checksumOf(v13),
      'state': v13,
    });
    final migrated = SaveCodec.decodeHead(head);
    expect(migrated.toJson()['stateVersion'], 26);
    expect(migrated.secondOfDay, 9 * 3600);
    expect(migrated.worldMap.currentBuildingId, 'store');
    expect(migrated.worldMap.ownedBuildingIds, isEmpty);
    expect(migrated.finance.accounts['income.rent'], 0);
    expect(migrated.finance.accounts['income.salary'], 0);
    expect(migrated.businessStarted, isTrue);
    expect(migrated.phone.layout.isInstalled('whatsapp'), isTrue);
    expect(migrated.finance.reportPnlBaseline['income.rent'], 0);
    expect(migrated.finance.accounts['income.adRevenue'], 0);
    expect(migrated.finance.reportPnlBaseline['income.adRevenue'], 0);
    expect(migrated.finance.accounts['asset.vehicles'], 0);
    expect(migrated.tube.adsWatchedToday, 0);
    expect(migrated.vehicles.galleryOpen, isFalse);
    expect(migrated.contracts.ownListings, hasLength(1));
    expect(migrated.contracts.ownListings.single.offers, isEmpty);
    expect(migrated.contracts.ownListings.single.priceKurus, 2500000);
    expect(migrated.social.player.firstName, '');
    expect(migrated.social.player.lastName, '');
    expect(migrated.social.player.birthDate, '');
    expect(migrated.social.player.hasIdentity, isFalse);
    expect(migrated.worldMap.homeBuildingId, isNull);
    expect(() => LedgerMath.assertBalanced(migrated), returnsNormally);
  });

  test('v14 kaydı v26e migrate edilir: reklam/maaş geliri, Tube, araçlar ve NetWork eklenir', () {
    final v14 = fundedTestGame(content).toJson();
    v14['stateVersion'] = 14;
    final fin = Map<String, dynamic>.from(v14['finance'] as Map);
    final accounts = Map<String, dynamic>.from(fin['accounts'] as Map);
    accounts.remove('income.adRevenue');
    fin['accounts'] = accounts;
    final baseline = Map<String, dynamic>.from(fin['reportPnlBaseline'] as Map);
    baseline.remove('income.adRevenue');
    fin['reportPnlBaseline'] = baseline;
    accounts.remove('asset.vehicles');
    fin['accounts'] = accounts;
    v14['finance'] = fin;
    v14.remove('tube');
    v14.remove('vehicles');

    final head = jsonEncode({
      'formatVersion': 14,
      'revision': 0,
      'checksum': SaveCodec.checksumOf(v14),
      'state': v14,
    });
    final migrated = SaveCodec.decodeHead(head);
    expect(migrated.toJson()['stateVersion'], 26);
    expect(migrated.secondOfDay, 9 * 3600);
    expect(migrated.worldMap.currentBuildingId, 'store');
    expect(migrated.worldMap.ownedBuildingIds, isEmpty);
    expect(migrated.finance.accounts['income.salary'], 0);
    expect(migrated.finance.accounts['liability.creditCard'], 0);
    expect(migrated.banking.cards, isEmpty);
    expect(migrated.career.experienceDays, 0);
    expect(migrated.businessStarted, isTrue);
    expect(migrated.finance.accounts['income.adRevenue'], 0);
    expect(migrated.finance.reportPnlBaseline['income.adRevenue'], 0);
    expect(migrated.finance.accounts['asset.vehicles'], 0);
    expect(migrated.tube.adsRemainingOn(1), 3);
    expect(migrated.vehicles.vehicles, isEmpty);
    expect(() => LedgerMath.assertBalanced(migrated), returnsNormally);
  });

  test('silme ve yeni oyun aynı yuvada yeniden başlatılabilir', () async {
    final start = fundedTestGame(content);
    await repo.createSlot(slotId: 1, name: 'Silinecek', initialState: start);
    await repo.deleteSlot(1);
    expect(await repo.listSlots(), isEmpty);
    expect(await repo.lastSlotId(), isNull);
    expect(() => repo.loadSlot(1), throwsA(isA<SaveException>()));

    final fresh = fundedTestGame(content, seed: 5);
    await repo.createSlot(slotId: 1, name: 'Yeni', initialState: fresh);
    final loaded = await repo.loadSlot(1);
    expect(loaded.name, 'Yeni');
    expect(loaded.state.seed, 5);
  });

  test('yuvadaki özet bozuksa head üzerinden yeniden kurulur', () async {
    final start = fundedTestGame(content);
    await repo.createSlot(slotId: 2, name: 'Özet Onarımı', initialState: start);
    await Hive.box<dynamic>('save_index').put('slot_2', 'bozuk');
    final slots = await repo.listSlots();
    expect(slots.length, 1);
    expect(slots.single.slotId, 2);
    expect(slots.single.name, 'Kayıt 2');
    expect(slots.single.revision, 0);
  });
}
