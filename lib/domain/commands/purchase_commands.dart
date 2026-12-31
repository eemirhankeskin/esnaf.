import '../../core/game_exception.dart';
import '../../core/money.dart';
import '../content/content_models.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../finance/ledger.dart';
import 'card_commands.dart';
import 'command_outcome.dart';

/// Tekrarlanabilir satın alma mekaniği: bir gider hesabından nakit veya
/// seçili banka/kredi kartıyla ödeme yapar. İleride mağaza içi alışveriş,
/// uygulama satın alma ve benzeri akışlarda yeniden kullanılır.
abstract final class PurchaseCommands {
  static CommandOutcome pay({
    required GameState base,
    required GameContent content,
    required int amountKurus,
    required String debitAccount,
    required String description,
    String? cardId,
    String txType = 'purchase_cash',
  }) {
    if (amountKurus <= 0) throw const GameException('Tutar sıfırdan büyük olmalı.');
    if (cardId != null) {
      return CardCommands.spendWithCard(
        base: base,
        content: content,
        cardId: cardId,
        amountKurus: amountKurus,
        description: description,
        debitAccount: debitAccount,
      );
    }
    if (!Accounts.all.contains(debitAccount)) throw const GameException('Geçersiz gider hesabı.');
    final state = nextRevisionState(base);
    final ledger = LedgerWriter(
      state,
      txDay: state.currentDayNumber,
      maxRecentTransactions: content.balance.maxRecentTransactions,
    );
    if (!ledger.canAfford(amountKurus)) {
      throw GameException('Yeterli likit yok. Gereken: ${formatMoney(amountKurus, whole: true)}.');
    }
    ledger.post(txType, description, (tx) {
      tx.debit(debitAccount, amountKurus);
      tx.credit(Accounts.cash, amountKurus);
    });
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: List.unmodifiable(ledger.journal),
      message: '${formatMoney(amountKurus, whole: true)} nakit ödendi.',
    );
  }
}
