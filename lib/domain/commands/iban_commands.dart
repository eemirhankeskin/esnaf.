import 'dart:math' as math;

import '../../core/game_exception.dart';
import '../../core/money.dart';
import '../content/content_models.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../entities/social.dart';
import '../finance/banking_ops.dart';
import '../finance/iban_math.dart';
import '../finance/ledger.dart';
import '../phone/phone_ops.dart';
import '../social/social_ops.dart';
import 'banking_commands.dart';
import 'command_outcome.dart';

/// IBAN ile dışarıya para gönderme komutu.
///
/// - Kendi diğer banka hesabına gönderim, bankalar arası transfer komutuna yönlenir.
/// - Çalışan (maaş/avans), tedarikçi ve mülk sahibi ödemeleri ilgili borç/gider hesabına yazılır.
/// - Diğer kişilere ve tanınmayan IBAN'lara gönderim özkaynaktan çıkar (`equity.drawings`).
abstract final class IbanCommands {
  static CommandOutcome sendTransfer({
    required GameState base,
    required GameContent content,
    required String fromBankId,
    required String recipientIban,
    required String recipientName,
    required int amountKurus,
    String? recipientNpcId,
    String? paymentKind,
  }) {
    final fromBank = content.banksById[fromBankId];
    if (fromBank == null) throw const GameException('Banka bulunamadı.');
    if (!base.banking.hasAccount(fromBankId)) {
      throw GameException('${fromBank.name} vadesiz hesabın yok.');
    }
    if (amountKurus <= 0) throw const GameException('Tutar sıfırdan büyük olmalı.');
    final iban = IbanMath.normalize(recipientIban);
    if (!IbanMath.isValid(iban)) {
      throw const GameException('Geçersiz IBAN. “TR” ile başlayan 26 karakterli bir IBAN gir.');
    }
    final npc = recipientNpcId == null ? null : content.npcsById[recipientNpcId];
    final name = recipientName.trim().isNotEmpty ? recipientName.trim() : (npc?.name ?? '');
    if (name.isEmpty) throw const GameException('Alıcı adını gir.');

    final ownIban = IbanMath.ibanFor(seed: base.seed, bankId: fromBankId);
    if (iban == ownIban) {
      throw const GameException('Kendi hesabına transfer yapamazsın.');
    }
    final ibanBank = IbanMath.ownBankIdFromIban(iban);
    if (ibanBank != null && content.banksById.containsKey(ibanBank)) {
      final targetIban = IbanMath.ibanFor(seed: base.seed, bankId: ibanBank);
      if (iban == targetIban) {
        if (ibanBank == fromBankId) throw const GameException('Kaynak ve hedef aynı hesap.');
        if (!base.banking.hasAccount(ibanBank)) {
          throw GameException('${content.bankName(ibanBank)} vadesiz hesabın yok.');
        }
        return BankingCommands.transferBetweenBanks(
          base: base,
          content: content,
          fromBankId: fromBankId,
          toBankId: ibanBank,
          amountKurus: amountKurus,
        );
      }
    }

    final available = base.banking.demandOf(fromBankId);
    if (available < amountKurus) {
      throw GameException(
        '${fromBank.name} vadesiz bakiyesi yetersiz. Kullanılabilir: ${formatMoney(available, whole: true)}.',
      );
    }

    final state = nextRevisionState(base);
    final ledger = LedgerWriter(
      state,
      txDay: state.currentDayNumber,
      maxRecentTransactions: content.balance.maxRecentTransactions,
    );

    final category = npc?.category;
    if (paymentKind != null) {
      final (liability, expense, typeLabel) = switch (paymentKind) {
        'rent' => (Accounts.rentPayable, Accounts.rent, 'kira'),
        'utilities' => (Accounts.utilitiesPayable, Accounts.utilities, 'fatura'),
        'wages' => (Accounts.wagesPayable, Accounts.salary, 'maaş'),
        'bakery' => (Accounts.bakeryPayable, Accounts.other, 'fırın'),
        'other' => (Accounts.otherPayable, Accounts.other, 'diğer gider'),
        _ => (null, Accounts.other, 'ödeme'),
      };
      final outstanding = liability == null ? 0 : math.max(0, -state.finance.balance(liability));
      final payablePart = math.min(amountKurus, outstanding);
      final extra = amountKurus - payablePart;
      ledger.post(
        'bank_iban_payment',
        '$name ödemesi ($typeLabel)',
        (tx) {
          if (liability != null) tx.debit(liability, payablePart);
          tx.debit(expense, extra);
          tx.credit(Accounts.cash, amountKurus);
        },
        cashFromBankId: fromBankId,
        relatedId: fromBankId,
      );
    } else if (category == 'sirket') {
      final outstanding = math.max(0, -state.finance.balance(Accounts.wagesPayable));
      final payablePart = math.min(amountKurus, outstanding);
      final extra = amountKurus - payablePart;
      ledger.post(
        'bank_iban_payment',
        '${npc!.name} ödemesi (maaş/avans)',
        (tx) {
          tx.debit(Accounts.wagesPayable, payablePart);
          tx.debit(Accounts.salary, extra);
          tx.credit(Accounts.cash, amountKurus);
        },
        cashFromBankId: fromBankId,
        relatedId: fromBankId,
      );
    } else if (category == 'ticaret') {
      ledger.post(
        'bank_iban_payment',
        '${npc!.name} ödemesi (tedarikçi)',
        (tx) {
          tx.debit(Accounts.other, amountKurus);
          tx.credit(Accounts.cash, amountKurus);
        },
        cashFromBankId: fromBankId,
        relatedId: fromBankId,
      );
    } else if (category == 'emlak') {
      final outstandingRent = math.max(0, -state.finance.balance(Accounts.rentPayable));
      final payablePart = math.min(amountKurus, outstandingRent);
      final extra = amountKurus - payablePart;
      ledger.post(
        'bank_iban_payment',
        '${npc!.name} kira/emlak ödemesi',
        (tx) {
          tx.debit(Accounts.rentPayable, payablePart);
          tx.debit(Accounts.rent, extra);
          tx.credit(Accounts.cash, amountKurus);
        },
        cashFromBankId: fromBankId,
        relatedId: fromBankId,
      );
    } else {
      ledger.post(
        'owner_drawing',
        'Sahibe ödeme / kişisel transfer: $name',
        (tx) {
          tx.debit(Accounts.drawings, amountKurus);
          tx.credit(Accounts.cash, amountKurus);
        },
        cashFromBankId: fromBankId,
        relatedId: fromBankId,
      );
    }

    final rel = BankingOps.relationship(state, fromBankId);
    rel.transfers++;
    BankingOps.addPoints(state, fromBankId, 1);

    if (npc != null) {
      final npcState = SocialOps.ensureNpc(state, npc);
      npcState.lastInteractionDay = state.currentDayNumber;
      npcState.needLevel = (npcState.needLevel - 15).clamp(0, 100);
      final personal = npc.category == 'aile' || npc.category == 'sosyal';
      if (personal) {
        npcState.relationship = (npcState.relationship + 2).clamp(0, 100);
        npcState.trust = (npcState.trust + 1).clamp(0, 100);
      } else if (category == 'sirket' || category == 'ticaret' || category == 'emlak') {
        npcState.relationship = (npcState.relationship + 3).clamp(0, 100);
        npcState.trust = (npcState.trust + 2).clamp(0, 100);
        npcState.loyalty = (npcState.loyalty + 2).clamp(0, 100);
      }
      npcState.addMemory(
        NpcMemory(
          day: state.currentDayNumber,
          text: personal
              ? '${formatMoney(amountKurus, whole: true)} gönderdi.'
              : '${formatMoney(amountKurus, whole: true)} ödeme aldı.',
          kind: 'event',
          importance: 60,
        ),
      );
    }

    PhoneOps.pushNotification(
      state,
      appId: fromBankId,
      title: fromBank.name,
      body: npc != null
          ? '${formatMoney(amountKurus, whole: true)}, $name adlı kişiye gönderildi.'
          : '${formatMoney(amountKurus, whole: true)}, $name hesabına gönderildi.',
    );

    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: List.unmodifiable(ledger.journal),
      message: '${formatMoney(amountKurus, whole: true)} $name hesabına gönderildi.',
    );
  }
}
