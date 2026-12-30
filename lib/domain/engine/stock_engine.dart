import '../../core/money.dart';
import '../content/content_models.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../finance/ledger.dart';
import '../market/stock_math.dart';
import '../phone/phone_ops.dart';

/// Borsa günlük fazı: her 30 günde bir elde tutulan hisseler için temettü öder.
/// Temettü likit nakde (`asset.cash`) eklenir, gelir `income.dividend` hesabına yazılır.
abstract final class StockEngine {
  static void run({
    required GameState state,
    required GameContent content,
    required int targetDay,
    required LedgerWriter ledger,
  }) {
    if (targetDay <= 0 || targetDay % StockMath.dividendIntervalDays != 0) return;
    var totalPaid = 0;
    final parts = <String>[];
    for (final stock in content.stocks) {
      final holding = state.portfolio.holdings[stock.symbol];
      if (holding == null || holding.quantity <= 0) continue;
      final perShare = StockMath.dividendPerShare(stock);
      if (perShare <= 0) continue;
      final amount = perShare * holding.quantity;
      ledger.post('stock_dividend', '${stock.symbol} temettüsü (${holding.quantity} adet)', (tx) {
        tx.debit(Accounts.cash, amount);
        tx.credit(Accounts.dividendIncome, amount);
      }, relatedId: stock.symbol);
      totalPaid += amount;
      parts.add('${stock.symbol} ${formatMoney(amount, whole: true)}');
    }
    if (totalPaid <= 0) return;
    PhoneOps.pushNotification(
      state,
      appId: 'borsa',
      title: 'Temettü ödendi',
      body: '${parts.join(', ')} hesabına yattı.',
    );
  }
}
