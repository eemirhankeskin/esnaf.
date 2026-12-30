import '../../core/game_exception.dart';
import '../../core/money.dart';
import '../content/content_models.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../finance/bank_math.dart';
import '../finance/banking_ops.dart';
import '../finance/ledger.dart';
import '../phone/phone_ops.dart';
import 'command_outcome.dart';

/// Vadesiz hesap, bankalar arası transfer ve POS komutları.
abstract final class BankingCommands {
  static CommandOutcome openDemandAccount({
    required GameState base,
    required GameContent content,
    required String bankId,
  }) {
    final bank = content.banksById[bankId];
    if (bank == null) throw const GameException('Banka bulunamadı.');
    if (base.banking.hasAccount(bankId)) {
      throw GameException('${bank.name} vadesiz hesabın zaten açık.');
    }
    final state = nextRevisionState(base);
    BankingOps.ensureAccount(state, bankId);
    BankingOps.addPoints(state, bankId, 5);
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: const [],
      message: '${bank.name} vadesiz hesabın açıldı.',
    );
  }

  static CommandOutcome depositToDemand({
    required GameState base,
    required GameContent content,
    required String bankId,
    required int amountKurus,
  }) {
    final bank = content.banksById[bankId];
    if (bank == null) throw const GameException('Banka bulunamadı.');
    if (!base.banking.hasAccount(bankId)) {
      throw GameException('Önce ${bank.name} vadesiz hesabını aç.');
    }
    if (amountKurus <= 0) throw const GameException('Tutar sıfırdan büyük olmalı.');
    final state = nextRevisionState(base);
    if (!BankingOps.moveFreeCashToDemand(state, bankId, amountKurus)) {
      throw GameException('Serbest nakit yetersiz. Kullanılabilir: ${formatMoney(LedgerMath.freeCash(base), whole: true)}.');
    }
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: const [],
      message: '${formatMoney(amountKurus, whole: true)} ${bank.name} vadesiz hesabına yatırıldı.',
    );
  }

  static CommandOutcome withdrawFromDemand({
    required GameState base,
    required GameContent content,
    required String bankId,
    required int amountKurus,
  }) {
    final bank = content.banksById[bankId];
    if (bank == null) throw const GameException('Banka bulunamadı.');
    if (!base.banking.hasAccount(bankId)) {
      throw GameException('${bank.name} vadesiz hesabın yok.');
    }
    if (amountKurus <= 0) throw const GameException('Tutar sıfırdan büyük olmalı.');
    final state = nextRevisionState(base);
    if (!BankingOps.moveDemandToFreeCash(state, bankId, amountKurus)) {
      throw GameException('${bank.name} vadesiz bakiyesi yetersiz. Bakiye: ${formatMoney(base.banking.demandOf(bankId), whole: true)}.');
    }
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: const [],
      message: '${formatMoney(amountKurus, whole: true)} ${bank.name} hesabından serbest nakde çekildi.',
    );
  }

  static CommandOutcome transferBetweenBanks({
    required GameState base,
    required GameContent content,
    required String fromBankId,
    required String toBankId,
    required int amountKurus,
  }) {
    final fromBank = content.banksById[fromBankId];
    final toBank = content.banksById[toBankId];
    if (fromBank == null || toBank == null) throw const GameException('Banka bulunamadı.');
    if (fromBankId == toBankId) throw const GameException('Aynı bankaya transfer yapılamaz.');
    if (!base.banking.hasAccount(fromBankId)) {
      throw GameException('${fromBank.name} vadesiz hesabın yok.');
    }
    if (!base.banking.hasAccount(toBankId)) {
      throw GameException('${toBank.name} vadesiz hesabın yok.');
    }
    if (amountKurus <= 0) throw const GameException('Transfer tutarı sıfırdan büyük olmalı.');
    final fee = fromBank.transferFeeKurus;
    final sourceBalance = base.banking.demandOf(fromBankId);
    if (sourceBalance < amountKurus + fee) {
      throw GameException(
        '${fromBank.name} bakiyesi yetersiz. Gereken: ${formatMoney(amountKurus + fee, whole: true)} '
        '(transfer ${formatMoney(amountKurus, whole: true)} + ücret ${formatMoney(fee, whole: true)}).',
      );
    }

    final state = nextRevisionState(base);
    final b = content.balance;
    final ledger = LedgerWriter(state, txDay: state.currentDayNumber, maxRecentTransactions: b.maxRecentTransactions);
    if (fee > 0) {
      ledger.post(
        'bank_transfer_fee',
        '${fromBank.name} → ${toBank.name} transfer ücreti',
        (tx) {
          tx.debit(Accounts.bankFees, fee);
          tx.credit(Accounts.cash, fee);
        },
        cashFromBankId: fromBankId,
        relatedId: fromBankId,
      );
    }
    if (!BankingOps.debitDemand(state, fromBankId, amountKurus)) {
      throw const GameException('Kaynak hesap bakiyesi yetersiz.');
    }
    BankingOps.creditDemand(state, toBankId, amountKurus);
    final fromRel = BankingOps.relationship(state, fromBankId);
    final toRel = BankingOps.relationship(state, toBankId);
    fromRel.transfers++;
    toRel.transfers++;
    BankingOps.addPoints(state, fromBankId, 1);
    BankingOps.addPoints(state, toBankId, 1);
    PhoneOps.pushNotification(
      state,
      appId: fromBankId,
      title: fromBank.name,
      body: '${formatMoney(amountKurus, whole: true)}, ${toBank.name} hesabına gönderildi.',
    );
    PhoneOps.pushNotification(
      state,
      appId: toBankId,
      title: toBank.name,
      body: '${formatMoney(amountKurus, whole: true)} hesabına geldi (${fromBank.name}).',
    );
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: List.unmodifiable(ledger.journal),
      message: '${formatMoney(amountKurus, whole: true)} ${fromBank.name} → ${toBank.name} aktarıldı. '
          'Ücret: ${formatMoney(fee, whole: true)}.',
    );
  }

  static CommandOutcome applyPos({
    required GameState base,
    required GameContent content,
    required String bankId,
  }) {
    final bank = content.banksById[bankId];
    if (bank == null) throw const GameException('Banka bulunamadı.');
    if (base.banking.posBankId == bankId) {
      throw GameException('${bank.name} POS hizmetin zaten aktif.');
    }
    final state = nextRevisionState(base);
    BankingOps.ensureAccount(state, bankId);
    state.banking.posBankId = bankId;
    state.banking.posStartedDay = state.currentDayNumber;
    state.banking.posNextFeeDay = _nextMonthFirstDayNumber(state);
    final rel = BankingOps.relationship(state, bankId);
    rel.posApplications++;
    BankingOps.addPoints(state, bankId, 4);
    LedgerMath.assertBalanced(state);
    final commission = BankMath.posCommissionBps(state, bank);
    return CommandOutcome(
      state: state,
      journal: const [],
      message: '${bank.name} POS hizmeti aktif. Komisyon ${formatRateBps(commission)} · '
          'hesaba geçiş ${bank.posSettlementDays == 0 ? 'aynı gün' : '${bank.posSettlementDays} gün sonra'}.',
    );
  }

  static int _nextMonthFirstDayNumber(GameState state) {
    final clock = state.clock;
    final upcoming = clock.dateForUpcoming(state.day);
    final daysUntilNextMonth = clock.daysInMonth(upcoming) - upcoming.day + 1;
    return state.currentDayNumber + daysUntilNextMonth;
  }
}
