import '../../core/game_exception.dart';
import '../../core/money.dart';
import '../content/content_models.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../entities/investments.dart';
import '../finance/ledger.dart';
import '../market/stock_math.dart';
import 'command_outcome.dart';

/// Borsa uygulaması hisse alım-satım komutları.
/// Alımda `asset.investments` artar, satışta kâr `income.investmentGain`,
/// zarar `expense.investmentLoss` hesabına yazılır; defter her işlemde dengelenir.
abstract final class StockCommands {
  static CommandOutcome buy({
    required GameState base,
    required GameContent content,
    required String symbol,
    required int quantity,
  }) {
    final stock = content.stocksBySymbol[symbol];
    if (stock == null) throw const GameException('Hisse bulunamadı.');
    if (quantity <= 0) throw const GameException('Adet sıfırdan büyük olmalı.');
    if (quantity > 100000) throw const GameException('Tek seferde en fazla 100.000 adet alınabilir.');
    final price = StockMath.price(base, stock);
    final total = price * quantity;
    if (LedgerMath.cash(base) < total) {
      throw GameException('Yeterli likit nakit yok. Gereken: ${formatMoney(total, whole: true)}.');
    }
    final state = nextRevisionState(base);
    final ledger = LedgerWriter(state, txDay: state.currentDayNumber, maxRecentTransactions: content.balance.maxRecentTransactions);
    ledger.post('stock_buy', '${stock.symbol} hisse alımı ($quantity adet)', (tx) {
      tx.debit(Accounts.investments, total);
      tx.credit(Accounts.cash, total);
    }, relatedId: stock.symbol);
    final existing = state.portfolio.holdings[symbol];
    if (existing == null) {
      state.portfolio.holdings[symbol] = StockHolding(symbol: symbol, quantity: quantity, totalCostKurus: total);
    } else {
      existing.quantity += quantity;
      existing.totalCostKurus += total;
    }
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: List.unmodifiable(ledger.journal),
      message: '$quantity adet ${stock.symbol} alındı · ${formatMoney(total, whole: true)}.',
    );
  }

  static CommandOutcome sell({
    required GameState base,
    required GameContent content,
    required String symbol,
    required int quantity,
  }) {
    final stock = content.stocksBySymbol[symbol];
    if (stock == null) throw const GameException('Hisse bulunamadı.');
    if (quantity <= 0) throw const GameException('Adet sıfırdan büyük olmalı.');
    final holding = base.portfolio.holdings[symbol];
    if (holding == null || holding.quantity < quantity) {
      throw GameException('Yeterli adet yok. Elindeki: ${holding?.quantity ?? 0} adet.');
    }
    final price = StockMath.price(base, stock);
    final proceeds = price * quantity;
    final costBasis = (holding.totalCostKurus * quantity / holding.quantity).round();
    final gain = proceeds - costBasis;
    final state = nextRevisionState(base);
    final ledger = LedgerWriter(state, txDay: state.currentDayNumber, maxRecentTransactions: content.balance.maxRecentTransactions);
    ledger.post('stock_sell', '${stock.symbol} hisse satışı ($quantity adet)', (tx) {
      tx.debit(Accounts.cash, proceeds);
      tx.credit(Accounts.investments, costBasis);
      if (gain > 0) tx.credit(Accounts.investmentGain, gain);
      if (gain < 0) tx.debit(Accounts.investmentLoss, -gain);
    }, relatedId: stock.symbol);
    final updated = state.portfolio.holdings[symbol]!;
    updated.quantity -= quantity;
    updated.totalCostKurus -= costBasis;
    if (updated.quantity <= 0) {
      state.portfolio.holdings.remove(symbol);
    } else if (updated.totalCostKurus < 0) {
      updated.totalCostKurus = 0;
    }
    LedgerMath.assertBalanced(state);
    final gainText = gain >= 0 ? 'kâr ${formatMoney(gain, whole: true)}' : 'zarar ${formatMoney(-gain, whole: true)}';
    return CommandOutcome(
      state: state,
      journal: List.unmodifiable(ledger.journal),
      message: '$quantity adet ${stock.symbol} satıldı · ${formatMoney(proceeds, whole: true)} ($gainText).',
    );
  }
}
