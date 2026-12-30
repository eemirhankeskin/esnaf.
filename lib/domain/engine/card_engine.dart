import 'dart:math' as math;

import '../../core/money.dart';
import '../content/content_models.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../finance/ledger.dart';
import '../phone/phone_ops.dart';
import 'message_sink.dart';

/// Kredi kartı ekstre kesimi ve vadesi geçen borçlar için gecikme ücreti.
abstract final class CardEngine {
  static void run({
    required GameState state,
    required GameContent content,
    required int targetDay,
    required DateTime date,
    required LedgerWriter ledger,
  }) {
    final b = content.balance;
    for (final card in state.banking.cards) {
      if (!card.isActive || !card.isCredit) continue;
      if (date.day == card.statementDay && card.lastStatementDay != targetDay) {
        card.lastStatementDay = targetDay;
        card.statementDebtKurus = card.debtKurus;
        card.minPaymentKurus = card.debtKurus * 3000 ~/ 10000;
        card.statementDueDay = card.debtKurus > 0 ? targetDay + 10 : 0;
        if (card.debtKurus > 0) {
          PhoneOps.pushNotification(
            state,
            appId: card.bankId,
            title: content.bankName(card.bankId),
            body: 'Kredi kartı ekstren hazır: ${formatMoney(card.debtKurus, whole: true)} borç, asgari ödeme ${formatMoney(card.minPaymentKurus, whole: true)}.',
          );
          pushMessage(
            state,
            maxInbox: b.maxInbox,
            day: targetDay,
            category: 'finans',
            severity: 'info',
            title: 'Kredi kartı ekstresi',
            body: '${content.bankName(card.bankId)} kredi kartı (**** ${card.last4}) ekstresi: '
                '${formatMoney(card.debtKurus, whole: true)} borç. Son ödeme günü ${targetDay + 10}.',
            target: 'finance',
          );
        }
      }
      if (card.statementDueDay > 0 && targetDay >= card.statementDueDay && card.statementDebtKurus > 0) {
        final fee = math.max(1, card.statementDebtKurus * 250 ~/ 10000);
        ledger.post('credit_card_late_fee', '${content.bankName(card.bankId)} kredi kartı gecikme ücreti', (tx) {
          tx.debit(Accounts.fees, fee);
          tx.credit(Accounts.creditCard, fee);
        }, relatedId: card.id);
        card.debtKurus += fee;
        card.availableLimitKurus = math.max(0, card.availableLimitKurus - fee);
        state.finance.creditScore = (state.finance.creditScore - 5).clamp(b.creditScoreMin, b.creditScoreMax);
        card.statementDueDay = 0;
        PhoneOps.pushNotification(
          state,
          appId: card.bankId,
          title: content.bankName(card.bankId),
          body: 'Kredi kartı ödemesi gecikti; ${formatMoney(fee, whole: true)} gecikme ücreti borca eklendi.',
        );
        pushMessage(
          state,
          maxInbox: b.maxInbox,
          day: targetDay,
          category: 'finans',
          severity: 'warning',
          title: 'Kredi kartı ödemesi gecikti',
          body: '${content.bankName(card.bankId)} kredi kartı son ödeme günü geçti. '
              '${formatMoney(fee, whole: true)} gecikme ücreti borca eklendi ve kredi notun 5 puan düştü.',
          target: 'finance',
        );
      }
    }
  }
}
