import '../content/content_models.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../finance/ledger.dart';
import 'message_sink.dart';

/// Günü gelen siparişleri teslim alır: Yoldaki mal → Stok.
abstract final class OperationsEngine {
  static int receiveOrders({
    required GameState state,
    required GameContent content,
    required int targetDay,
    required LedgerWriter ledger,
  }) {
    final arriving = state.orders.where((o) => o.arrivalDay <= targetDay).toList();
    if (arriving.isEmpty) return 0;

    var totalUnits = 0;
    var totalCost = 0;
    for (final order in arriving) {
      final ps = state.products[order.productId];
      if (ps == null) continue;
      ps.stockUnits += order.quantity;
      ps.totalCostKurus += order.totalCostKurus;
      totalUnits += order.quantity;
      totalCost += order.totalCostKurus;
      ledger.post('goods_receipt', '${content.productName(order.productId)} teslim alındı', (tx) {
        tx.debit(Accounts.inventory, order.totalCostKurus);
        tx.credit(Accounts.goodsInTransit, order.totalCostKurus);
      }, relatedId: order.id);
    }
    state.orders.removeWhere((o) => arriving.contains(o));

    pushMessage(
      state,
      maxInbox: content.balance.maxInbox,
      day: targetDay,
      category: 'tedarik',
      severity: 'info',
      title: 'Siparişler teslim alındı',
      body: '${arriving.length} kalem, $totalUnits adet ürün raflara eklendi.',
      target: 'market',
    );
    return totalCost;
  }
}
