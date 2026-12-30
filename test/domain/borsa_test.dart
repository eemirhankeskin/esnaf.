import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/core/game_exception.dart';
import 'package:is_simulasyonu/domain/commands/stock_commands.dart';
import 'package:is_simulasyonu/domain/engine/stock_engine.dart';
import 'package:is_simulasyonu/domain/entities/finance.dart';
import 'package:is_simulasyonu/domain/finance/ledger.dart';
import 'package:is_simulasyonu/domain/market/stock_math.dart';

import '../test_helpers.dart';

void main() {
  late final content = loadTestContent();

  test('hisse fiyatları dinamik ve gün 0 için pozitif', () {
    final state = fundedTestGame(content);
    expect(content.stocks, isNotEmpty);
    final stock = content.stocks.first;
    final p0 = StockMath.price(state, stock);
    expect(p0, greaterThan(0));
    final later = state.deepCopy()
      ..day = 9
      ..economy.consumerConfidence = 80
      ..economy.gdpGrowthBps = 600;
    final p9 = StockMath.price(later, stock);
    expect(p9, isNot(p0));
    expect(StockMath.previousPrice(later, stock), greaterThan(0));
  });

  test('hisse alımı ve satışı defteri dengeler; kâr/zarar gelir-gidere yazılır', () {
    final start = fundedTestGame(content);
    final stock = content.stocks.first;
    final price = StockMath.price(start, stock);

    final bought = StockCommands.buy(base: start, content: content, symbol: stock.symbol, quantity: 10).state;
    LedgerMath.assertBalanced(bought);
    expect(bought.portfolio.holdings[stock.symbol]!.quantity, 10);
    expect(bought.portfolio.holdings[stock.symbol]!.totalCostKurus, price * 10);
    expect(bought.finance.balance(Accounts.investments), price * 10);
    expect(bought.finance.balance(Accounts.cash), LedgerMath.cash(start) - price * 10);

    final later = bought.deepCopy()..day = 12;
    final sellPrice = StockMath.price(later, stock);
    final proceeds = sellPrice * 5;
    final costBasis = (price * 10 * 5 / 10).round();
    final gain = proceeds - costBasis;
    final sold = StockCommands.sell(base: later, content: content, symbol: stock.symbol, quantity: 5).state;
    LedgerMath.assertBalanced(sold);
    expect(sold.portfolio.holdings[stock.symbol]!.quantity, 5);
    expect(sold.finance.balance(Accounts.investments), price * 10 - costBasis);
    if (gain > 0) {
      expect(sold.finance.balance(Accounts.investmentGain), gain);
      expect(sold.finance.balance(Accounts.investmentLoss), 0);
    } else if (gain < 0) {
      expect(sold.finance.balance(Accounts.investmentLoss), -gain);
      expect(sold.finance.balance(Accounts.investmentGain), 0);
    }
    expect(sold.finance.balance(Accounts.cash), LedgerMath.cash(later) + proceeds);
  });

  test('fiyat geçmişi ve şirket haberleri deterministik üretilir', () {
    final state = fundedTestGame(content);
    final stock = content.stocks.first;
    final history = StockMath.history(state, stock);
    expect(history, hasLength(15));
    expect(history.last, StockMath.price(state, stock));
    final news = StockMath.newsFor(state, stock);
    expect(news, isNotEmpty);
    expect(StockMath.newsFor(state, stock), news);
    expect(StockMath.dividendPerShare(stock), greaterThan(0));
    expect(StockMath.nextDividendInDays(state), 30);
  });

  test('temettü 30 günde bir ödenir; gelir ve nakit artar, defter dengelenir', () {
    final start = fundedTestGame(content);
    final stock = content.stocks.first;
    final bought = StockCommands.buy(base: start, content: content, symbol: stock.symbol, quantity: 10).state;
    final perShare = StockMath.dividendPerShare(stock);
    final amount = perShare * 10;
    final cashBefore = LedgerMath.cash(bought);

    // 30'un katı olmayan günde ödeme yapılmaz.
    final noPay = bought.deepCopy()..day = 29;
    StockEngine.run(
      state: noPay,
      content: content,
      targetDay: 29,
      ledger: LedgerWriter(noPay, txDay: 29, maxRecentTransactions: 20),
    );
    expect(noPay.finance.balance(Accounts.dividendIncome), 0);

    final state = bought.deepCopy()..day = 29;
    StockEngine.run(
      state: state,
      content: content,
      targetDay: 30,
      ledger: LedgerWriter(state, txDay: 30, maxRecentTransactions: 20),
    );
    expect(state.finance.balance(Accounts.dividendIncome), -amount);
    expect(LedgerMath.cash(state), cashBefore + amount);
    expect(state.phone.notifications.first.appId, 'borsa');
    expect(state.phone.notifications.first.title, 'Temettü ödendi');
    expect(state.phone.notifications.first.body, contains(stock.symbol));
    LedgerMath.assertBalanced(state);
  });

  test('günlük simülasyon 30. günde temettü öder ve defter dengede kalır', () {
    final start = deepStockGame(content, fundedTestGame(content));
    final stock = content.stocksBySymbol['EMMK']!;
    final bought = StockCommands.buy(base: start, content: content, symbol: stock.symbol, quantity: 10).state;
    final after = runDays(content, bought, 30).state;
    expect(after.finance.balance(Accounts.dividendIncome), -StockMath.dividendPerShare(stock) * 10);
    LedgerMath.assertBalanced(after);
  });

  test('yetersiz nakit ve elde olmayan adet satışı reddedilir', () {
    final poor = newTestGame(content);
    final stock = content.stocks.first;
    expect(
      () => StockCommands.buy(base: poor, content: content, symbol: stock.symbol, quantity: 10),
      throwsA(isA<GameException>()),
    );
    expect(
      () => StockCommands.sell(base: poor, content: content, symbol: stock.symbol, quantity: 1),
      throwsA(isA<GameException>()),
    );
  });
}
