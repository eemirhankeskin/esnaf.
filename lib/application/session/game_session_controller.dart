import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/game_exception.dart';
import '../../domain/commands/bank_commands.dart';
import '../../domain/commands/banking_commands.dart';
import '../../domain/commands/card_commands.dart';
import '../../domain/career/career_attendance.dart';
import '../../domain/commands/business_commands.dart';
import '../../domain/commands/career_commands.dart';
import '../../domain/commands/command_outcome.dart';
import '../../domain/commands/contract_commands.dart';
import '../../domain/commands/food_commands.dart';
import '../../domain/commands/inbox_commands.dart';
import '../../domain/commands/iban_commands.dart';
import '../../domain/commands/map_commands.dart';
import '../../domain/commands/market_commands.dart';
import '../../domain/commands/message_action_commands.dart';
import '../../domain/commands/os_commands.dart';
import '../../domain/commands/phone_commands.dart';
import '../../domain/commands/stock_commands.dart';
import '../../domain/commands/social_commands.dart';
import '../../domain/commands/staff_commands.dart';
import '../../domain/commands/store_commands.dart';
import '../../domain/commands/time_commands.dart';
import '../../domain/commands/tube_commands.dart';
import '../../domain/commands/vehicle_commands.dart';
import '../../domain/content/content_models.dart';
import '../../domain/engine/daily_simulation.dart';
import '../../domain/entities/game_time.dart';
import 'time_flow.dart';
import '../../domain/engine/new_game_factory.dart';
import '../../domain/entities/game_state.dart';
import '../../domain/entities/operations.dart';
import '../../domain/map/map_travel.dart';
import '../../domain/phone/phone_ops.dart';
import '../../domain/repositories/game_repositories.dart';
import 'game_session.dart';
import 'providers.dart';

/// Aktif oturumu yönetir. Tüm mutasyonlar tek bir kuyruktan sırayla geçer;
/// simülasyon saf motorda çalışır, başarılı sonuç önce kaydedilir sonra yayınlanır.
class GameSessionController extends AsyncNotifier<GameSession?> {
  GameSession? _session;
  bool _busy = false;
  int _secondsSinceFlush = 0;
  int _clockCarrySeconds = 0;
  String? _savedClockKey;

  static String _clockKey(GameState s) =>
      '${s.day}:${s.time.absoluteGameMinutes}:${s.time.timeMode}:${s.time.activeActionId}:${s.time.actionRemainingGameSeconds}';

  void _trackSaved(GameState s) {
    _savedClockKey = _clockKey(s);
    _secondsSinceFlush = 0;
    _clockCarrySeconds = 0;
  }

  void _resetTimeSpeed() {
    ref.read(timeSpeedProvider.notifier).state = defaultTimeSpeed;
  }

  @override
  Future<GameSession?> build() async {
    _session = null;
    return null;
  }

  bool get _locked => _busy;

  Future<CommandResult> newGame(
    int slotId, {
    String? name,
    int? seed,
    String? firstName,
    String? lastName,
    String? birthDate,
  }) async {
    if (_locked) return const CommandResult(false, 'İşlem sürüyor.');
    _busy = true;
    try {
      final content = await ref.read(gameContentProvider.future);
      final actualSeed = seed ?? (DateTime.now().millisecondsSinceEpoch & 0x7FFFFFFF);
      final initial = NewGameFactory.create(
        content: content,
        seed: actualSeed,
        individualStart: true,
        firstName: firstName,
        lastName: lastName,
        birthDate: birthDate,
      );
      final player = initial.social.player;
      final slotLabel = name ?? (player.hasName ? player.fullName : 'Kayıt $slotId');
      final loaded = await ref.read(gameRepositoryProvider).createSlot(
            slotId: slotId,
            name: slotLabel,
            initialState: initial,
          );
      final session = GameSession(
        slotId: loaded.slotId,
        name: loaded.name,
        content: content,
        state: loaded.state,
        recoveredFromBackup: loaded.recoveredFromBackup,
      );
      _session = session;
      _resetTimeSpeed();
      _trackSaved(loaded.state);
      state = AsyncData(session);
      ref.invalidate(saveSlotsProvider);
      return CommandResult(true, '${loaded.state.company.name} kuruldu.');
    } on SaveException catch (e) {
      return CommandResult(false, e.message);
    } on GameException catch (e) {
      return CommandResult(false, e.message);
    } catch (e) {
      return CommandResult(false, 'Yeni oyun başlatılamadı: $e');
    } finally {
      _busy = false;
    }
  }

  Future<CommandResult> loadSlot(int slotId) async {
    if (_locked) return const CommandResult(false, 'İşlem sürüyor.');
    _busy = true;
    try {
      final content = await ref.read(gameContentProvider.future);
      final loaded = await ref.read(gameRepositoryProvider).loadSlot(slotId);
      _reconcileContent(content, loaded.state);
      final session = GameSession(
        slotId: loaded.slotId,
        name: loaded.name,
        content: content,
        state: loaded.state,
        recoveredFromBackup: loaded.recoveredFromBackup,
      );
      _session = session;
      _resetTimeSpeed();
      _trackSaved(loaded.state);
      state = AsyncData(session);
      await ref.read(gameRepositoryProvider).setLastSlot(slotId);
      return CommandResult(
        true,
        loaded.recoveredFromBackup ? 'Kayıt yedekten kurtarıldı.' : '${loaded.name} yüklendi.',
      );
    } on SaveException catch (e) {
      return CommandResult(false, e.message);
    } catch (e) {
      return CommandResult(false, 'Kayıt yüklenemedi: $e');
    } finally {
      _busy = false;
    }
  }

  /// Eski kayıtlarda sonradan eklenen (ör. yeni marka varyantı) ürünler için
  /// varsayılan ürün durumu oluşturur; böylece eski kayıtlar yeni içerikle açılır.
  void _reconcileContent(GameContent content, GameState state) {
    for (final p in content.products) {
      state.products.putIfAbsent(
        p.id,
        () => ProductState(
          productId: p.id,
          priceKurus: p.baseRetailKurus,
          minStock: p.defaultMinStock,
        ),
      );
    }
  }

  Future<void> closeSession() async {
    if (_locked) return;
    await flushClock();
    _session = null;
    _resetTimeSpeed();
    state = const AsyncData(null);
    ref.invalidate(saveSlotsProvider);
  }

  Future<CommandResult> deleteSlot(int slotId) async {
    if (_locked) return const CommandResult(false, 'İşlem sürüyor.');
    _busy = true;
    try {
      await ref.read(gameRepositoryProvider).deleteSlot(slotId);
      if (_session?.slotId == slotId) {
        _session = null;
        state = const AsyncData(null);
      }
      ref.invalidate(saveSlotsProvider);
      return const CommandResult(true, 'Kayıt silindi.');
    } on SaveException catch (e) {
      return CommandResult(false, e.message);
    } finally {
      _busy = false;
    }
  }

  Future<CommandResult> advanceDay() => _mutate((base, content, _) {
        final out = DailySimulation.advance(base: base, content: content, newRevision: base.revision + 1);
        final clock = out.state.clock;
        return CommandOutcome(
          state: out.state,
          journal: out.journal,
          message: '${clock.longDate(clock.dateForDayNumber(out.state.day))} tamamlandı.',
        );
      });

  /// Sürekli zamanı ilerletir: normal modda 1:1, eylem/uyku modunda 60×
  /// (hız çarpanıyla çarpılır). Gün dönümü 00:00'a ulaşılınca günlük
  /// simülasyon otomatik çalışır.
  void tickTime(Duration realDelta) {
    final current = _session;
    if (current == null || _busy) return;
    final gameState = current.state;
    final multiplier = ref.read(timeSpeedProvider);
    // Yolculukta bilgi süresi 10 oyun dakikası ise gerçekte 1 dakika geçer
    // (1 gerçek saniye = 10 oyun saniyesi); saat hızı çarpanı uygulanmaz.
    final traveling = gameState.time.isAction && (gameState.time.activeActionId?.startsWith('travel:') ?? false);
    final gameSeconds = traveling
        ? realDelta.inMilliseconds * TimeCommands.travelSpeed ~/ 1000
        : TimeCommands.gameSecondsFor(
            realDelta,
            timeMode: gameState.time.timeMode,
            speedMultiplier: multiplier,
          );
    if (gameSeconds <= 0) return;
    final fromAbs = gameState.time.absoluteGameMinutes;
    final beforeLat = gameState.worldMap.lat;
    final beforeLon = gameState.worldMap.lon;
    var travelFinishedInTick = false;
    var effectiveSeconds = gameSeconds;
    var actionFinished = false;
    String? finishedActionId;
    if (gameState.time.isAction) {
      final remaining = gameState.time.actionRemainingGameSeconds;
      if (gameSeconds >= remaining) {
        effectiveSeconds = remaining;
        finishedActionId = gameState.time.activeActionId;
        gameState.time.endAction();
        if (finishedActionId == 'work_shift') {
          // Vardiya tamamlandı: ücret ve etkiler ayrı komutla işlenir.
          scheduleMicrotask(() => unawaited(_settleWorkShift()));
        } else if (finishedActionId == 'wait_shift') {
          // Mesai saati geldi: vardiya otomatik başlatılır.
          scheduleMicrotask(() => unawaited(_settleShiftWait()));
        } else if (finishedActionId == 'work_overtime') {
          scheduleMicrotask(() => unawaited(_settleOvertime()));
        } else if (finishedActionId != null && finishedActionId.startsWith('food_wait:')) {
          PhoneOps.pushNotification(
            gameState,
            appId: 'harita',
            title: 'Siparişin hazır',
            body: 'Yemek siparişin hazır; afiyet olsun.',
          );
        } else if (finishedActionId != null && finishedActionId.startsWith('travel:')) {
          final route = gameState.worldMap.activeRoute;
          if (route != null) {
            final wm = gameState.worldMap;
            wm.lat = route.targetLat;
            wm.lon = route.targetLon;
            if (route.isPoi) {
              wm.currentPoiId = route.targetId;
              wm.currentBuildingId = null;
            } else {
              wm.currentBuildingId = route.targetId;
              wm.currentPoiId = null;
            }
            wm.discover(route.targetId);
            PhoneOps.pushNotification(
              gameState,
              appId: 'harita',
              title: 'Vardın',
              body: '${route.targetName} hedefine ulaştın.',
            );
          }
          gameState.worldMap.activeRoute = null;
          travelFinishedInTick = true;
        }
        actionFinished = true;
      } else {
        gameState.time.actionRemainingGameSeconds = remaining - gameSeconds;
      }
    }
    _clockCarrySeconds += effectiveSeconds;
    final minutes = _clockCarrySeconds ~/ 60;
    _clockCarrySeconds %= 60;
    if (minutes > 0) gameState.time.advanceMinutes(minutes);
    final toAbs = gameState.time.absoluteGameMinutes;
    if (toAbs > fromAbs) {
      CareerAttendance.processAdvance(
        state: gameState,
        content: current.content,
        fromAbsoluteMinute: fromAbs,
        toAbsoluteMinute: toAbs,
        beforeLat: travelFinishedInTick ? beforeLat : null,
        beforeLon: travelFinishedInTick ? beforeLon : null,
        beforeUntilAbsoluteMinute: travelFinishedInTick ? toAbs : null,
      );
    }
    final needsRollover = gameState.time.dayIndex > gameState.day;
    final next = current.copyWith(state: gameState);
    _session = next;
    state = AsyncData(next);
    _secondsSinceFlush += effectiveSeconds;
    if (needsRollover) {
      unawaited(_autoRollover());
    } else if (actionFinished || _secondsSinceFlush >= 300) {
      unawaited(flushClock());
    }
  }

  /// Saat 00:00'ı geçtiğinde her yeni gün için günlük simülasyonu otomatik
  /// çalıştırır ve kaydeder. Rapor/olaylar bu sırada oluşur.
  Future<void> _autoRollover() async {
    final current = _session;
    if (current == null || _busy) return;
    if (current.state.time.dayIndex <= current.state.day) return;
    _busy = true;
    state = AsyncData(current.copyWith(busy: true));
    try {
      var working = current;
      var guard = 0;
      while (working.state.time.dayIndex > working.state.day && guard < 31) {
        guard++;
        final out = DailySimulation.advance(
          base: working.state,
          content: working.content,
          newRevision: working.state.revision + 1,
        );
        await ref.read(gameRepositoryProvider).commitSlot(
              slotId: working.slotId,
              name: working.name,
              state: out.state,
              journal: out.journal,
            );
        working = working.copyWith(state: out.state, busy: true);
      }
      _trackSaved(working.state);
      _resetTimeSpeed();
      final next = working.copyWith(busy: false);
      _session = next;
      state = AsyncData(next);
      ref.invalidate(saveSlotsProvider);
    } on GameException {
      // İflas gibi nedenlerle gün kapanamazsa saat 23:59'da durur.
      final st = current.state;
      st.time.absoluteGameMinutes = st.day * 1440 + 1439;
      st.time.endAction();
      _clockCarrySeconds = 0;
      final next = current.copyWith(busy: false);
      _session = next;
      state = AsyncData(next);
    } catch (_) {
      final next = current.copyWith(busy: false);
      _session = next;
      state = AsyncData(next);
    } finally {
      _busy = false;
    }
  }

  /// Sürekli zamanı (mutlak dakika, eylem, son senkron damgası) kayda yazar.
  Future<void> flushClock() async {
    final current = _session;
    if (current == null || _locked) return;
    if (_savedClockKey == _clockKey(current.state)) {
      _secondsSinceFlush = 0;
      return;
    }
    _busy = true;
    final gameState = current.state;
    gameState.revision += 1;
    gameState.time.lastRealSyncMillis = DateTime.now().millisecondsSinceEpoch;
    try {
      await ref.read(gameRepositoryProvider).commitSlot(
            slotId: current.slotId,
            name: current.name,
            state: gameState,
            journal: const [],
          );
      _trackSaved(gameState);
      final next = current.copyWith(state: gameState, busy: false);
      _session = next;
      state = AsyncData(next);
      ref.invalidate(saveSlotsProvider);
    } catch (_) {
      gameState.revision -= 1;
    } finally {
      _busy = false;
    }
  }

  Future<CommandResult> startSleep() => _mutate(
        (s, c, _) => TimeCommands.sleep(base: s, content: c),
      );

  /// Günü tamamla: süren eylem yoksa saati gece yarısına taşır ve günlük
  /// simülasyonu (gün dönümü) çalıştırır.
  Future<CommandResult> completeDay() async {
    final current = _session;
    if (current == null) return const CommandResult(false, 'Aktif oturum yok.');
    if (_locked) return const CommandResult(false, 'İşlem sürüyor.');
    final gs = current.state;
    if (gs.time.isAction) {
      return const CommandResult(false, 'Süren bir eylem varken gün tamamlanamaz.');
    }
    final beforeDay = gs.day;
    if (!(gs.time.dayIndex > gs.day && gs.time.minuteOfDay == 0)) {
      final nextMidnight = (gs.time.dayIndex + 1) * GameTimeState.minutesPerDay;
      gs.time.absoluteGameMinutes = nextMidnight;
      gs.time.endAction();
      _clockCarrySeconds = 0;
      final next = current.copyWith(state: gs);
      _session = next;
      state = AsyncData(next);
    }
    await _autoRollover();
    final afterDay = _session?.state.day ?? beforeDay;
    if (afterDay <= beforeDay) {
      return const CommandResult(false, 'Gün kapanamadı (işletme iflas etmiş olabilir).');
    }
    return CommandResult(true, 'Gün tamamlandı.');
  }

  Future<CommandResult> orderFood({
    required String poiId,
    required String poiName,
    required String itemId,
    String paymentMethod = FoodCommands.payCash,
    String? cardId,
  }) =>
      _mutate(
        (s, c, _) => FoodCommands.orderFood(
          base: s,
          content: c,
          poiId: poiId,
          poiName: poiName,
          itemId: itemId,
          paymentMethod: paymentMethod,
          cardId: cardId,
        ),
      );

  Future<CommandResult> buyGrocery({
    required String poiName,
    required String itemId,
    String paymentMethod = FoodCommands.payCash,
    String? cardId,
  }) =>
      _mutate(
        (s, c, _) => FoodCommands.buyGrocery(
          base: s,
          content: c,
          poiName: poiName,
          itemId: itemId,
          paymentMethod: paymentMethod,
          cardId: cardId,
        ),
      );

  Future<CommandResult> setPrice(String productId, int priceKurus) => _mutate(
        (s, c, _) => MarketCommands.setPrice(base: s, content: c, productId: productId, priceKurus: priceKurus),
      );

  Future<CommandResult> placeOrder(String offerId, int quantity) => _mutate(
        (s, c, _) => MarketCommands.placeOrder(base: s, content: c, offerId: offerId, quantity: quantity),
      );

  Future<CommandResult> quickOrder() => _mutate(
        (s, c, _) => MarketCommands.quickOrder(base: s, content: c),
      );

  Future<CommandResult> hireEmployee() => _mutate(
        (s, c, _) => StaffCommands.hireEmployee(base: s, content: c),
      );

  Future<CommandResult> setSalary(String employeeId, int newSalaryKurus) => _mutate(
        (s, c, _) => StaffCommands.setSalary(
          base: s,
          content: c,
          employeeId: employeeId,
          newSalaryKurus: newSalaryKurus,
        ),
      );

  Future<CommandResult> fireEmployee(String employeeId) => _mutate(
        (s, c, _) => StaffCommands.fireEmployee(base: s, content: c, employeeId: employeeId),
      );

  Future<CommandResult> takeLoan(String bankId, int amountKurus, int termMonths) => _mutate(
        (s, c, _) => BankCommands.takeLoan(
          base: s,
          content: c,
          bankId: bankId,
          amountKurus: amountKurus,
          termMonths: termMonths,
        ),
      );

  Future<CommandResult> repayLoan(String loanId) => _mutate(
        (s, c, _) => BankCommands.repayLoan(base: s, content: c, loanId: loanId),
      );

  Future<CommandResult> openDeposit(String bankId, int amountKurus, int termDays) => _mutate(
        (s, c, _) => BankCommands.openDeposit(
          base: s,
          content: c,
          bankId: bankId,
          amountKurus: amountKurus,
          termDays: termDays,
        ),
      );

  Future<CommandResult> withdrawDeposit(String depositId) => _mutate(
        (s, c, _) => BankCommands.withdrawDeposit(base: s, content: c, depositId: depositId),
      );

  Future<CommandResult> openDemandAccount(String bankId) => _mutate(
        (s, c, _) => BankingCommands.openDemandAccount(base: s, content: c, bankId: bankId),
      );

  Future<CommandResult> depositToDemand(String bankId, int amountKurus) => _mutate(
        (s, c, _) => BankingCommands.depositToDemand(base: s, content: c, bankId: bankId, amountKurus: amountKurus),
      );

  Future<CommandResult> withdrawFromDemand(String bankId, int amountKurus) => _mutate(
        (s, c, _) => BankingCommands.withdrawFromDemand(base: s, content: c, bankId: bankId, amountKurus: amountKurus),
      );

  Future<CommandResult> transferBetweenBanks(String fromBankId, String toBankId, int amountKurus) => _mutate(
        (s, c, _) => BankingCommands.transferBetweenBanks(
          base: s,
          content: c,
          fromBankId: fromBankId,
          toBankId: toBankId,
          amountKurus: amountKurus,
        ),
      );

  Future<CommandResult> applyPos(String bankId) => _mutate(
        (s, c, _) => BankingCommands.applyPos(base: s, content: c, bankId: bankId),
      );

  Future<CommandResult> renameStore(String storeId, String newName) => _mutate(
        (s, c, _) => StoreCommands.renameStore(base: s, content: c, storeId: storeId, newName: newName),
      );

  Future<CommandResult> signLease({
    required String propertyId,
    required int offeredRentKurus,
    required int termMonths,
    required int annualIncreaseBps,
    required int depositMonths,
    required String maintenanceResponsible,
    required int earlyTerminationPenaltyMonths,
  }) =>
      _mutate(
        (s, c, _) => ContractCommands.signLease(
          base: s,
          content: c,
          propertyId: propertyId,
          offeredRentKurus: offeredRentKurus,
          termMonths: termMonths,
          annualIncreaseBps: annualIncreaseBps,
          depositMonths: depositMonths,
          maintenanceResponsible: maintenanceResponsible,
          earlyTerminationPenaltyMonths: earlyTerminationPenaltyMonths,
        ),
      );

  Future<CommandResult> buyCurrentProperty() => _mutate(
        (s, c, _) => ContractCommands.buyCurrentProperty(base: s, content: c),
      );

  Future<CommandResult> createOwnListing({required String kind, required int priceKurus}) => _mutate(
        (s, c, _) => ContractCommands.createOwnListing(base: s, content: c, kind: kind, priceKurus: priceKurus),
      );

  Future<CommandResult> removeOwnListing(String listingId) => _mutate(
        (s, c, _) => ContractCommands.removeOwnListing(base: s, content: c, listingId: listingId),
      );

  Future<CommandResult> acceptListingOffer({required String listingId, required String offerId}) => _mutate(
        (s, c, _) => ContractCommands.acceptListingOffer(base: s, content: c, listingId: listingId, offerId: offerId),
      );

  Future<CommandResult> rejectListingOffer({required String listingId, required String offerId}) => _mutate(
        (s, c, _) => ContractCommands.rejectListingOffer(base: s, content: c, listingId: listingId, offerId: offerId),
      );

  Future<CommandResult> counterListingOffer({
    required String listingId,
    required String offerId,
    required int counterKurus,
  }) =>
      _mutate(
        (s, c, _) => ContractCommands.counterListingOffer(
          base: s,
          content: c,
          listingId: listingId,
          offerId: offerId,
          counterKurus: counterKurus,
        ),
      );

  Future<CommandResult> toggleFavoriteProperty(String propertyId) => _mutate(
        (s, c, _) => ContractCommands.toggleFavoriteProperty(base: s, content: c, propertyId: propertyId),
      );

  Future<CommandResult> installApp(String appId) => _mutate(
        (s, c, _) => OsCommands.installApp(base: s, content: c, appId: appId),
      );

  Future<CommandResult> uninstallApp(String appId) => _mutate(
        (s, c, _) => OsCommands.uninstallApp(base: s, content: c, appId: appId),
      );

  Future<CommandResult> installWidget(String widgetId) => _mutate(
        (s, c, _) => OsCommands.installWidget(base: s, content: c, widgetId: widgetId),
      );

  Future<CommandResult> removeWidget(String widgetId) => _mutate(
        (s, c, _) => OsCommands.removeWidget(base: s, content: c, widgetId: widgetId),
      );

  Future<CommandResult> moveHomeItem({required String key, required int page, required int col, required int row}) => _mutate(
        (s, c, _) => OsCommands.moveHomeItem(base: s, content: c, key: key, page: page, col: col, row: row),
      );

  Future<CommandResult> startBusiness(String companyName) => _mutate(
        (s, c, _) => BusinessCommands.startBusiness(base: s, content: c, companyName: companyName),
      );

  Future<CommandResult> buyBuilding(String buildingId) => _mutate(
        (s, c, _) => MapCommands.buyBuilding(base: s, content: c, buildingId: buildingId),
      );

  Future<CommandResult> rentHome(String buildingId) => _mutate(
        (s, c, _) => MapCommands.rentHome(base: s, content: c, buildingId: buildingId),
      );

  Future<CommandResult> buyOsmBuilding({
    required String buildingId,
    required String name,
    required int areaM2,
    required String kind,
  }) =>
      _mutate(
        (s, c, _) => MapCommands.buyOsmBuilding(
          base: s,
          content: c,
          buildingId: buildingId,
          name: name,
          areaM2: areaM2,
          kind: kind,
        ),
      );

  Future<CommandResult> travelTo({required String targetId, required String mode}) => _mutate(
        (s, c, _) => MapCommands.travelTo(base: s, content: c, targetId: targetId, mode: mode),
      );

  /// Hedefe yola çıkar; yolculuk boyunca zaman 60× hızla (1 oyun saati = 1
  /// gerçek dakika) ilerler. Konum ve ücret anında işlenir.
  static String _travelActionLabel(String mode) {
    return switch (mode) {
      'taxi' => 'Taksiyle yolda',
      'transit' => 'Toplu taşımada',
      _ => 'Yürüyerek yolda',
    };
  }

  Future<CommandResult> topUpTransitCard(int amountKurus, {String? cardId}) => _mutate(
        (s, c, _) => MapCommands.topUpTransitCard(base: s, content: c, amountKurus: amountKurus, cardId: cardId),
      );

  Future<CommandResult> buyAbonman({String? cardId}) => _mutate(
        (s, c, _) => MapCommands.buyAbonman(base: s, content: c, cardId: cardId),
      );

  Future<CommandResult> startTravel({
    required String targetId,
    required String mode,
    String paymentMethod = MapCommands.payCash,
    String? cardId,
  }) async {
    final current = _session;
    if (current == null) return const CommandResult(false, 'Aktif oturum yok.');
    if (_locked) return const CommandResult(false, 'Önceki işlemin tamamlanmasını bekle.');
    if (current.state.time.isAction) {
      return const CommandResult(false, 'Zaten bir yolculuk/eylem sürüyor.');
    }
    TravelQuote? quote;
    try {
      quote = MapCommands.quoteFor(base: current.state, content: current.content, targetId: targetId, mode: mode);
    } on GameException catch (e) {
      return CommandResult(false, e.message);
    }
    final label = _travelActionLabel(mode);
    final result = await _mutate(
      (s, c, _) => MapCommands.travelTo(
        base: s,
        content: c,
        targetId: targetId,
        mode: mode,
        actionLabel: label,
        paymentMethod: paymentMethod,
        cardId: cardId,
      ),
    );
    if (!result.ok) return result;
    return CommandResult(true, '${result.message} Yolculuk başladı (~${quote.minutes} dk).');
  }

  /// Haritadaki bir POI noktasına 60× eylem olarak yola çıkar.
  Future<CommandResult> startTravelToPoint({
    required String targetId,
    required String targetName,
    required double lat,
    required double lon,
    required String mode,
    String paymentMethod = MapCommands.payCash,
    String? cardId,
  }) async {
    final current = _session;
    if (current == null) return const CommandResult(false, 'Aktif oturum yok.');
    if (_locked) return const CommandResult(false, 'Önceki işlemin tamamlanmasını bekle.');
    if (current.state.time.isAction) {
      return const CommandResult(false, 'Zaten bir yolculuk/eylem sürüyor.');
    }
    TravelQuote? quote;
    try {
      quote = MapCommands.quoteForPoint(base: current.state, lat: lat, lon: lon, mode: mode);
    } on GameException catch (e) {
      return CommandResult(false, e.message);
    }
    final label = _travelActionLabel(mode);
    final result = await _mutate(
      (s, c, _) => MapCommands.travelToPoint(
        base: s,
        content: c,
        targetId: targetId,
        targetName: targetName,
        targetLat: lat,
        targetLon: lon,
        mode: mode,
        actionLabel: label,
        paymentMethod: paymentMethod,
        cardId: cardId,
      ),
    );
    if (!result.ok) return result;
    return CommandResult(true, '${result.message} Yolculuk başladı (~${quote.minutes} dk).');
  }

  Future<CommandResult> updateCareerProfile({
    required String fullName,
    required String headline,
    required String about,
    required String education,
  }) =>
      _mutate(
        (s, c, _) => CareerCommands.updateProfile(
          base: s,
          content: c,
          fullName: fullName,
          headline: headline,
          about: about,
          education: education,
        ),
      );

  Future<CommandResult> applyJob(String jobId) => _mutate(
        (s, c, _) => CareerCommands.applyJob(base: s, content: c, jobId: jobId),
      );

  Future<CommandResult> withdrawJobApplication(String applicationId) => _mutate(
        (s, c, _) => CareerCommands.withdrawApplication(base: s, content: c, applicationId: applicationId),
      );

  Future<CommandResult> acceptJob(String applicationId) => _mutate(
        (s, c, _) => CareerCommands.acceptJob(base: s, content: c, applicationId: applicationId),
      );

  Future<CommandResult> quitJob() => _mutate(
        (s, c, _) => CareerCommands.quitJob(base: s, content: c),
      );

  Future<CommandResult> setSalaryBank(String bankId) => _mutate(
        (s, c, _) => CareerCommands.setSalaryBank(base: s, content: c, bankId: bankId),
      );

  Future<CommandResult> requestRaise() => _mutate(
        (s, c, _) => CareerCommands.requestRaise(base: s, content: c),
      );

  Future<CommandResult> setWeeklyLeaveDay(int day) => _mutate(
        (s, c, _) => CareerCommands.setWeeklyLeaveDay(base: s, content: c, day: day),
      );

  Future<CommandResult> workShift() => _mutate(
        (s, c, _) => CareerCommands.startWorkShift(base: s, content: c),
      );

  Future<CommandResult> waitForShift() => _mutate(
        (s, c, _) => CareerCommands.waitForShift(base: s, content: c),
      );

  Future<void> _settleWorkShift() async {
    if (_locked) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      if (_session == null) return;
    }
    await _mutate((s, c, _) => CareerCommands.completeWorkShift(base: s, content: c));
  }

  Future<void> _settleShiftWait() async {
    var attempts = 0;
    while (_locked && attempts < 50) {
      attempts++;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    if (_session == null) return;
    final result = await _mutate((s, c, _) => CareerCommands.startWorkShift(base: s, content: c));
    final current = _session;
    if (!result.ok && current != null) {
      PhoneOps.pushNotification(
        current.state,
        appId: 'isim',
        title: 'Vardiya başlatılamadı',
        body: result.message,
      );
    }
  }

  Future<CommandResult> acceptOvertime() => _mutate(
        (s, c, _) => CareerCommands.acceptOvertime(base: s, content: c),
      );

  Future<CommandResult> rejectOvertime() => _mutate(
        (s, c, _) => CareerCommands.rejectOvertime(base: s, content: c),
      );

  Future<void> _settleOvertime() async {
    if (_locked) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      if (_session == null) return;
    }
    await _mutate((s, c, _) => CareerCommands.completeOvertime(base: s, content: c));
  }

  Future<CommandResult> applyDebitCard(String bankId) => _mutate(
        (s, c, _) => CardCommands.applyDebitCard(base: s, content: c, bankId: bankId),
      );

  Future<CommandResult> applyCreditCard(String bankId) => _mutate(
        (s, c, _) => CardCommands.applyCreditCard(base: s, content: c, bankId: bankId),
      );

  Future<CommandResult> toggleCardFreeze(String cardId) => _mutate(
        (s, c, _) => CardCommands.toggleFreeze(base: s, content: c, cardId: cardId),
      );

  Future<CommandResult> cancelCard(String cardId) => _mutate(
        (s, c, _) => CardCommands.cancelCard(base: s, content: c, cardId: cardId),
      );

  Future<CommandResult> payCreditCard(String cardId, int amountKurus) => _mutate(
        (s, c, _) => CardCommands.payCreditCard(base: s, content: c, cardId: cardId, amountKurus: amountKurus),
      );

  Future<CommandResult> spendWithCard({
    required String cardId,
    required int amountKurus,
    required String description,
    required String debitAccount,
  }) =>
      _mutate(
        (s, c, _) => CardCommands.spendWithCard(
          base: s,
          content: c,
          cardId: cardId,
          amountKurus: amountKurus,
          description: description,
          debitAccount: debitAccount,
        ),
      );

  Future<CommandResult> setWallpaper(String wallpaperId) => _mutate(
        (s, c, _) => PhoneCommands.setWallpaper(base: s, content: c, wallpaperId: wallpaperId),
      );

  Future<CommandResult> saveNote({String? noteId, required String title, required String body}) => _mutate(
        (s, c, _) => PhoneCommands.saveNote(base: s, content: c, noteId: noteId, title: title, body: body),
      );

  Future<CommandResult> deleteNote(String noteId) => _mutate(
        (s, c, _) => PhoneCommands.deleteNote(base: s, content: c, noteId: noteId),
      );

  Future<CommandResult> togglePinNote(String noteId) => _mutate(
        (s, c, _) => PhoneCommands.togglePinNote(base: s, content: c, noteId: noteId),
      );

  Future<CommandResult> sendIbanTransfer({
    required String fromBankId,
    required String recipientIban,
    required String recipientName,
    required int amountKurus,
    String? recipientNpcId,
    String? paymentKind,
  }) =>
      _mutate(
        (s, c, _) => IbanCommands.sendTransfer(
          base: s,
          content: c,
          fromBankId: fromBankId,
          recipientIban: recipientIban,
          recipientName: recipientName,
          amountKurus: amountKurus,
          recipientNpcId: recipientNpcId,
          paymentKind: paymentKind,
        ),
      );

  Future<CommandResult> watchTubeAd() => _mutate(
        (s, c, _) => TubeCommands.watchAd(base: s, content: c),
      );

  Future<CommandResult> openGallery() => _mutate(
        (s, c, _) => VehicleCommands.openGallery(base: s, content: c),
      );

  Future<CommandResult> buyNewCar(String carId, {bool forGallery = false}) => _mutate(
        (s, c, _) => VehicleCommands.buyNewCar(base: s, content: c, carId: carId, forGallery: forGallery),
      );

  Future<CommandResult> buyUsedCar(String carId) => _mutate(
        (s, c, _) => VehicleCommands.buyUsedCar(base: s, content: c, carId: carId),
      );

  Future<CommandResult> sellVehicle(String vehicleId) => _mutate(
        (s, c, _) => VehicleCommands.sellVehicle(base: s, content: c, vehicleId: vehicleId),
      );

  Future<CommandResult> listGalleryVehicle(String vehicleId) => _mutate(
        (s, c, _) => VehicleCommands.listGalleryVehicle(base: s, content: c, vehicleId: vehicleId),
      );

  Future<CommandResult> unlistGalleryVehicle(String vehicleId) => _mutate(
        (s, c, _) => VehicleCommands.unlistGalleryVehicle(base: s, content: c, vehicleId: vehicleId),
      );

  Future<CommandResult> serviceVehicle({String? vehicleId}) => _mutate(
        (s, c, _) => VehicleCommands.serviceVehicle(base: s, content: c, vehicleId: vehicleId),
      );

  Future<CommandResult> buyStock(String symbol, int quantity) => _mutate(
        (s, c, _) => StockCommands.buy(base: s, content: c, symbol: symbol, quantity: quantity),
      );

  Future<CommandResult> sellStock(String symbol, int quantity) => _mutate(
        (s, c, _) => StockCommands.sell(base: s, content: c, symbol: symbol, quantity: quantity),
      );

  Future<CommandResult> addPhoto({required String label, required String scene}) => _mutate(
        (s, c, _) => PhoneCommands.addPhoto(base: s, content: c, label: label, scene: scene),
      );

  Future<CommandResult> removePhoto(String photoId) => _mutate(
        (s, c, _) => PhoneCommands.removePhoto(base: s, content: c, photoId: photoId),
      );

  Future<CommandResult> recordCall(String npcId, int durationSeconds) => _mutate(
        (s, c, _) => PhoneCommands.recordCall(base: s, content: c, npcId: npcId, durationSeconds: durationSeconds),
      );

  Future<CommandResult> answerIncomingCall(String callId) => _mutate(
        (s, c, _) => PhoneCommands.answerIncomingCall(base: s, content: c, callId: callId),
      );

  Future<CommandResult> finishIncomingCall(String callId, int durationSeconds) => _mutate(
        (s, c, _) => PhoneCommands.finishIncomingCall(
          base: s,
          content: c,
          callId: callId,
          durationSeconds: durationSeconds,
        ),
      );

  Future<CommandResult> markNotificationRead(String notificationId) {
    final current = _session;
    if (current == null) return Future.value(const CommandResult(false, 'Aktif oturum yok.'));
    final entry = current.state.phone.notifications.where((n) => n.id == notificationId).toList();
    if (entry.isEmpty || entry.first.read) return Future.value(CommandResult.okEmpty);
    return _mutate((s, c, _) => PhoneCommands.markNotificationRead(base: s, content: c, notificationId: notificationId));
  }

  Future<CommandResult> markAllNotificationsRead() {
    final current = _session;
    if (current == null) return Future.value(const CommandResult(false, 'Aktif oturum yok.'));
    if (current.state.phone.notifications.every((n) => n.read)) return Future.value(CommandResult.okEmpty);
    return _mutate((s, c, _) => PhoneCommands.markAllNotificationsRead(base: s, content: c));
  }

  Future<CommandResult> sendChatText(String npcId, String text) => _mutate(
        (s, c, _) => MessageActionCommands.sendChatText(base: s, content: c, npcId: npcId, text: text),
      );

  Future<CommandResult> executeChatAction(String npcId, String messageId) => _mutate(
        (s, c, _) => MessageActionCommands.executeChatAction(base: s, content: c, npcId: npcId, messageId: messageId),
      );

  Future<CommandResult> meetNpc(String npcId) => _mutate(
        (s, c, _) => SocialCommands.meetNpc(base: s, content: c, npcId: npcId),
      );

  Future<CommandResult> sendChatMessage(String npcId, String optionId) => _mutate(
        (s, c, _) => SocialCommands.sendChatMessage(base: s, content: c, npcId: npcId, optionId: optionId),
      );

  Future<CommandResult> spendTimeWithNpc(String npcId) => _mutate(
        (s, c, _) => SocialCommands.spendTimeWithNpc(base: s, content: c, npcId: npcId),
      );

  Future<CommandResult> callWithTopic(String npcId, String topicId, int durationSeconds) => _mutate(
        (s, c, _) => SocialCommands.callWithTopic(
          base: s,
          content: c,
          npcId: npcId,
          topicId: topicId,
          durationSeconds: durationSeconds,
        ),
      );

  Future<CommandResult> restAtHome() => _mutate(
        (s, c, _) => SocialCommands.restAtHome(base: s, content: c),
      );

  Future<CommandResult> markChatRead(String npcId) {
    final current = _session;
    if (current == null) return Future.value(const CommandResult(false, 'Aktif oturum yok.'));
    if (!current.state.social.messages.any((m) => m.npcId == npcId && !m.read)) {
      return Future.value(CommandResult.okEmpty);
    }
    return _mutate((s, c, _) => SocialCommands.markChatRead(base: s, npcId: npcId));
  }

  Future<CommandResult> markRead(String messageId) {
    final current = _session;
    if (current == null) return Future.value(const CommandResult(false, 'Aktif oturum yok.'));
    final message = current.state.inbox.where((m) => m.id == messageId).firstOrNull;
    if (message == null || message.read) return Future.value(CommandResult.okEmpty);
    return _mutate((s, c, _) => InboxCommands.markRead(base: s, content: c, messageId: messageId));
  }

  Future<CommandResult> markAllRead() {
    final current = _session;
    if (current == null) return Future.value(const CommandResult(false, 'Aktif oturum yok.'));
    if (current.state.inbox.every((m) => m.read)) return Future.value(CommandResult.okEmpty);
    return _mutate((s, c, _) => InboxCommands.markAllRead(base: s, content: c));
  }

  Future<CommandResult> _mutate(CommandOutcome Function(GameState base, GameContent content, dynamic clock) fn) async {
    final current = _session;
    if (current == null) return const CommandResult(false, 'Aktif oturum yok.');
    if (_locked) return const CommandResult(false, 'Önceki işlemin tamamlanmasını bekle.');
    _busy = true;
    state = AsyncData(current.copyWith(busy: true));
    try {
      final outcome = fn(current.state, current.content, null);
      final fromAbs = current.state.time.absoluteGameMinutes;
      final toAbs = outcome.state.time.absoluteGameMinutes;
      if (toAbs > fromAbs) {
        CareerAttendance.processAdvance(
          state: outcome.state,
          content: current.content,
          fromAbsoluteMinute: fromAbs,
          toAbsoluteMinute: toAbs,
        );
      }
      await ref.read(gameRepositoryProvider).commitSlot(
            slotId: current.slotId,
            name: current.name,
            state: outcome.state,
            journal: outcome.journal,
          );
      _trackSaved(outcome.state);
      final next = current.copyWith(state: outcome.state, busy: false);
      _session = next;
      state = AsyncData(next);
      ref.invalidate(saveSlotsProvider);
      if (outcome.state.time.dayIndex > outcome.state.day) {
        // Komut saati gece yarısını aştıysa günlük simülasyonu hemen tetikle.
        scheduleMicrotask(() => unawaited(_autoRollover()));
      }
      return CommandResult(true, outcome.message);
    } on GameException catch (e) {
      state = AsyncData(current.copyWith(busy: false));
      return CommandResult(false, e.message);
    } on SaveException catch (e) {
      state = AsyncData(current.copyWith(busy: false));
      return CommandResult(false, 'Kayıt hatası: ${e.message}');
    } catch (e) {
      state = AsyncData(current.copyWith(busy: false));
      return CommandResult(false, 'İşlem tamamlanamadı: $e');
    } finally {
      _busy = false;
    }
  }
}
