import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/core/game_exception.dart';
import 'package:is_simulasyonu/domain/commands/stock_commands.dart';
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
