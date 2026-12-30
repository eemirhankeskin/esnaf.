import 'dart:math' as math;

import '../../core/game_exception.dart';
import '../../core/money.dart';
import '../content/content_models.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../entities/payment_cards.dart';
import '../finance/banking_ops.dart';
import '../finance/card_math.dart';
import '../finance/ledger.dart';
import 'command_outcome.dart';

/// Banka kartı / kredi kartı başvurusu, dondurma, iptal, harcama ve ödeme.
abstract final class CardCommands {
  static CommandOutcome applyDebitCard({
    required GameState base,
    required GameContent content,
    required String bankId,
  }) {
    final bank = content.banksById[bankId];
    if (bank == null) throw const GameException('Banka bulunamadı.');
    if (!base.banking.hasAccount(bankId)) {
      throw GameException('${bank.name} banka kartı için önce vadesiz hesap açmalısın. Hesap sekmesinden vadesiz hesabını açabilirsin.');
    }
    if (base.banking.cards.any((c) => c.bankId == bankId && c.isDebit && c.status != 'cancelled')) {
      throw GameException('${bank.name} için zaten aktif bir banka kartın var.');
    }
    final state = nextRevisionState(base);
    final seq = state.nextId;
    final id = state.allocateId('card');
    final card = CardMath.generate(
      id: id,
      seed: state.seed,
      sequence: seq,
      bank: bank,
      type: 'debit',
      holderName: state.career.fullName,
      baseYear: state.clock.dateForUpcoming(state.day).year,
      openedDay: state.currentDayNumber,
      creditScore: state.finance.creditScore,
    );
    state.banking.cards.add(card);
    BankingOps.addPoints(state, bankId, 2);
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: const [],
      message: '${bank.name} banka kartın hazır: **** ${card.last4}.',
    );
  }

  static CommandOutcome applyCreditCard({
    required GameState base,
    required GameContent content,
    required String bankId,
  }) {
    final bank = content.banksById[bankId];
    if (bank == null) throw const GameException('Banka bulunamadı.');
    if (!base.banking.hasAccount(bankId)) {
      throw GameException('${bank.name} kredi kartı için önce vadesiz hesap açmalısın. Hesap sekmesinden vadesiz hesabını açabilirsin.');
    }
    if (base.banking.cards.any((c) => c.bankId == bankId && c.isCredit && c.status != 'cancelled')) {
      throw GameException('${bank.name} için zaten aktif bir kredi kartın var.');
    }
    final score = base.finance.creditScore;
    if (score < bank.loanMinScore) {
      throw GameException('${bank.name} kredi kartı için en az ${bank.loanMinScore} kredi notu ister. Notun: $score.');
    }
    final state = nextRevisionState(base);
    final seq = state.nextId;
    final id = state.allocateId('card');
    final card = CardMath.generate(
      id: id,
      seed: state.seed,
      sequence: seq,
      bank: bank,
      type: 'credit',
      holderName: state.career.fullName,
      baseYear: state.clock.dateForUpcoming(state.day).year,
      openedDay: state.currentDayNumber,
      creditScore: state.finance.creditScore,
    );
    state.banking.cards.add(card);
    BankingOps.addPoints(state, bankId, 3);
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: const [],
      message: '${bank.name} kredi kartın onaylandı: limit ${formatMoney(card.creditLimitKurus, whole: true)}.',
    );
  }

  static CommandOutcome toggleFreeze({
    required GameState base,
    required GameContent content,
    required String cardId,
  }) {
    final card = _findCard(base, cardId);
    if (card.status == 'cancelled') throw const GameException('İptal edilmiş kart kullanılamaz.');
    final state = nextRevisionState(base);
    final updated = _findCard(state, cardId);
    updated.status = updated.status == 'frozen' ? 'active' : 'frozen';
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: const [],
      message: updated.status == 'frozen' ? 'Kart donduruldu.' : 'Kart yeniden aktif.',
    );
  }

  static CommandOutcome cancelCard({
    required GameState base,
    required GameContent content,
    required String cardId,
  }) {
    final card = _findCard(base, cardId);
    if (card.status == 'cancelled') throw const GameException('Kart zaten iptal edilmiş.');
    if (card.isCredit && card.debtKurus > 0) {
      throw GameException('Kartı iptal etmeden önce ${formatMoney(card.debtKurus, whole: true)} borcunu kapatmalısın.');
    }
    final state = nextRevisionState(base);
    _findCard(state, cardId).status = 'cancelled';
    LedgerMath.assertBalanced(state);
    return CommandOutcome(state: state, journal: const [], message: 'Kart iptal edildi.');
  }

  static CommandOutcome payCreditCard({
    required GameState base,
    required GameContent content,
    required String cardId,
    required int amountKurus,
  }) {
    final card = _findCard(base, cardId);
    if (!card.isCredit) throw const GameException('Bu bir banka kartı; borç ödemesi yok.');
    if (card.status == 'cancelled') throw const GameException('İptal edilmiş kart için ödeme yapılamaz.');
    if (amountKurus <= 0) throw const GameException('Ödeme tutarı sıfırdan büyük olmalı.');
    if (amountKurus > card.debtKurus) {
      throw GameException('Ödeme borcundan fazla olamaz. Güncel borç: ${formatMoney(card.debtKurus, whole: true)}.');
    }
    final bank = content.banksById[card.bankId];
    if (bank == null) throw const GameException('Banka bulunamadı.');
    final available = base.banking.demandOf(card.bankId);
    if (available < amountKurus) {
      throw GameException(
        '${bank.name} vadesiz bakiyesi yetersiz. Gereken: ${formatMoney(amountKurus, whole: true)}, bakiye: ${formatMoney(available, whole: true)}.',
      );
    }
    final state = nextRevisionState(base);
    final updated = _findCard(state, cardId);
    final ledger = LedgerWriter(
      state,
      txDay: state.currentDayNumber,
      maxRecentTransactions: content.balance.maxRecentTransactions,
    );
    ledger.post('credit_card_payment', '${bank.name} kredi kartı ödemesi', (tx) {
      tx.debit(Accounts.creditCard, amountKurus);
      tx.credit(Accounts.cash, amountKurus);
    }, cashFromBankId: card.bankId, relatedId: cardId);
    updated.debtKurus -= amountKurus;
    updated.availableLimitKurus = math.min(updated.creditLimitKurus, updated.availableLimitKurus + amountKurus);
    updated.statementDebtKurus = math.max(0, updated.statementDebtKurus - amountKurus);
    if (updated.statementDebtKurus == 0) {
      updated.minPaymentKurus = 0;
      updated.statementDueDay = 0;
    } else {
      updated.minPaymentKurus = math.min(updated.minPaymentKurus, updated.statementDebtKurus);
    }
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: List.unmodifiable(ledger.journal),
      message: '${formatMoney(amountKurus, whole: true)} kredi kartı borcu ödendi. Kalan borç: ${formatMoney(updated.debtKurus, whole: true)}.',
    );
  }

  /// Kartla alışveriş / ödeme: debit kartta ilgili vadesiz hesaptan, kredi kartında
  /// kart limitinden harcama yapılır. [debitAccount] alınan mal/hizmetin muhasebe hesabıdır.
  static CommandOutcome spendWithCard({
    required GameState base,
    required GameContent content,
    required String cardId,
    required int amountKurus,
    required String description,
    required String debitAccount,
  }) {
    final card = _findCard(base, cardId);
    if (!card.isActive) throw const GameException('Kart aktif değil (dondurulmuş veya iptal edilmiş).');
    if (amountKurus <= 0) throw const GameException('Tutar sıfırdan büyük olmalı.');
    if (!Accounts.all.contains(debitAccount)) throw const GameException('Geçersiz harcama hesabı.');
    final bank = content.banksById[card.bankId];
    if (bank == null) throw const GameException('Banka bulunamadı.');
    if (card.isDebit && base.banking.demandOf(card.bankId) < amountKurus) {
      throw GameException(
        '${bank.name} banka kartı bakiyesi yetersiz. Bakiye: ${formatMoney(base.banking.demandOf(card.bankId), whole: true)}.',
      );
    }
    if (card.isCredit && base.banking.cards.firstWhere((c) => c.id == cardId).availableLimitKurus < amountKurus) {
      throw GameException('Kredi kartı limiti yetersiz. Kullanılabilir limit: ${formatMoney(card.availableLimitKurus, whole: true)}.');
    }
    final state = nextRevisionState(base);
    final updated = _findCard(state, cardId);
    final ledger = LedgerWriter(
      state,
      txDay: state.currentDayNumber,
      maxRecentTransactions: content.balance.maxRecentTransactions,
    );
    if (updated.isDebit) {
      ledger.post('card_payment', '$description (${updated.network} **** ${updated.last4})', (tx) {
        tx.debit(debitAccount, amountKurus);
        tx.credit(Accounts.cash, amountKurus);
      }, cashFromBankId: card.bankId, relatedId: cardId);
    } else {
      ledger.post('card_payment', '$description (${updated.network} **** ${updated.last4})', (tx) {
        tx.debit(debitAccount, amountKurus);
        tx.credit(Accounts.creditCard, amountKurus);
      }, relatedId: cardId);
      updated.debtKurus += amountKurus;
      updated.availableLimitKurus = math.max(0, updated.availableLimitKurus - amountKurus);
    }
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: List.unmodifiable(ledger.journal),
      message: '${formatMoney(amountKurus, whole: true)} kartla ödendi (**** ${updated.last4}).',
    );
  }

  static PaymentCard _findCard(GameState state, String cardId) {
    final card = state.banking.cards.where((c) => c.id == cardId).firstOrNull;
    if (card == null) throw const GameException('Kart bulunamadı.');
    return card;
  }
}
