import '../../core/money.dart';
import '../content/content_models.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../finance/ledger.dart';
import 'message_sink.dart';

/// Yerel fırın her sabah ekmek stoğunu hedef adede tamamlar.
/// Bedel fırına borç (`liability.bakeryPayable`) yazılır; borç [BakeryConfig.creditLimitKurus]
/// sınırına ulaşırsa teslimat durur, ödeme yapılınca yeniden başlar.
abstract final class BakeryEngine {
  static int run({
    required GameState state,
    required GameContent content,
    required int targetDay,
    required LedgerWriter ledger,
  }) {
    final bakery = content.bakery;
    final product = content.productsById[bakery.productId];
    final ps = state.products[bakery.productId];
    if (product == null || ps == null) return 0;

    final missing = bakery.dailyTargetStock - ps.stockUnits;
    if (missing <= 0) return 0;
    final room = state.store.capacityUnits - state.reservedCapacityUnits;
    if (room <= 0) return 0;

    final debt = -state.finance.balance(Accounts.bakeryPayable);
    final creditLeft = bakery.creditLimitKurus - debt;
    if (creditLeft <= 0) {
      emitOnce(
        state,
        currentDay: targetDay,
        maxInbox: content.balance.maxInbox,
        key: 'bakery_credit_limit',
        cooldownDays: 3,
        category: 'tedarik',
        severity: 'warning',
        title: 'Fırın teslimatı durdu',
        body: '${bakery.name} borcu ${formatMoney(bakery.creditLimitKurus, whole: true)} limitine ulaştı. '
            'Fırın ödemesi yapıldığında teslimat yeniden başlar.',
        target: 'market',
      );
      return 0;
    }

    var quantity = missing < room ? missing : room;
    final maxByCredit = creditLeft ~/ bakery.unitPriceKurus;
    var limitedByCredit = false;
    if (quantity > maxByCredit) {
      quantity = maxByCredit;
      limitedByCredit = true;
    }
    if (quantity <= 0) return 0;

    final cost = quantity * bakery.unitPriceKurus;
    ps.stockUnits += quantity;
    ps.totalCostKurus += cost;
    ledger.post('bakery_delivery', '${bakery.name} günlük ekmek teslimatı ($quantity adet)', (tx) {
      tx.debit(Accounts.inventory, cost);
      tx.credit(Accounts.bakeryPayable, cost);
    });

    if (targetDay == 1) {
      pushMessage(
        state,
        maxInbox: content.balance.maxInbox,
        day: targetDay,
        category: 'tedarik',
        severity: 'info',
        title: '${bakery.name} ekmek getirmeye başladı',
        body: '${bakery.name} her sabah ekmek stoğunu ${bakery.dailyTargetStock} adede tamamlar. '
            '${product.name} artık tedarikçi siparişiyle değil, fırından günlük gelir.',
        target: 'market',
      );
    } else if (limitedByCredit) {
      emitOnce(
        state,
        currentDay: targetDay,
        maxInbox: content.balance.maxInbox,
        key: 'bakery_credit_limited',
        cooldownDays: 3,
        category: 'tedarik',
        severity: 'warning',
        title: 'Fırın teslimatı kısıtlandı',
        body: '${bakery.name} borç limiti nedeniyle bugün yalnızca $quantity adet ekmek getirdi.',
        target: 'market',
      );
    }
    return cost;
  }
}
