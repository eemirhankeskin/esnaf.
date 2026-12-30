import '../content/content_models.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import 'iban_math.dart';

/// Mail'deki bir ödeme bildiriminin türü.
enum MailPaymentKind { rent, utilities, wages, bakery, other }

/// Mail'den "Öde" denince seçilen bankaya taşınacak önceden doldurulmuş transfer.
class PendingBankTransfer {
  const PendingBankTransfer({
    required this.bankId,
    required this.recipientName,
    required this.recipientIban,
    required this.amountKurus,
    this.recipientNpcId,
    this.paymentKind,
    this.label,
  });

  final String bankId;
  final String recipientName;
  final String recipientIban;
  final int amountKurus;
  final String? recipientNpcId;
  final String? paymentKind;
  final String? label;
}

/// Bir mail bildirimine bağlı güncel ödenecek tutar ve alıcı bilgisi.
class MailPayment {
  const MailPayment({
    required this.kind,
    required this.label,
    required this.amountKurus,
    required this.recipientName,
    required this.recipientIban,
    this.recipientNpcId,
  });

  final MailPaymentKind kind;
  final String label;
  final int amountKurus;
  final String recipientName;
  final String recipientIban;
  final String? recipientNpcId;

  String get paymentKind => kind.name;

  PendingBankTransfer forBank(String bankId) => PendingBankTransfer(
        bankId: bankId,
        recipientName: recipientName,
        recipientIban: recipientIban,
        amountKurus: amountKurus,
        recipientNpcId: recipientNpcId,
        paymentKind: paymentKind,
        label: label,
      );
}

/// Mail'deki bir bildirimin ödenebilir olup olmadığını ve güncel borcu döndürür.
/// Tutar her zaman defterdeki güncel ödenmemiş borç bakiyesinden hesaplanır.
MailPayment? mailPaymentFor({
  required InboxMessage message,
  required GameState state,
  required GameContent content,
}) {
  final title = message.title;
  MailPaymentKind? kind;
  if (title.contains('Kira ihlali')) {
    kind = MailPaymentKind.rent;
  } else if (title.contains('Fırın teslimatı')) {
    kind = MailPaymentKind.bakery;
  } else if (title == 'Bakım onarım gideri') {
    kind = MailPaymentKind.other;
  } else if (title.contains('Ödeme yapılamadı')) {
    if (title.contains('Maaş')) {
      kind = MailPaymentKind.wages;
    } else if (title.contains('Kira')) {
      kind = MailPaymentKind.rent;
    } else if (title.contains('Fatura')) {
      kind = MailPaymentKind.utilities;
    } else if (title.contains('Fırın')) {
      kind = MailPaymentKind.bakery;
    } else if (title.contains('Diğer')) {
      kind = MailPaymentKind.other;
    }
  }
  if (kind == null) return null;

  final account = switch (kind) {
    MailPaymentKind.rent => Accounts.rentPayable,
    MailPaymentKind.utilities => Accounts.utilitiesPayable,
    MailPaymentKind.wages => Accounts.wagesPayable,
    MailPaymentKind.bakery => Accounts.bakeryPayable,
    MailPaymentKind.other => Accounts.otherPayable,
  };
  final amount = -state.finance.balance(account);
  if (amount <= 0) return null;

  switch (kind) {
    case MailPaymentKind.rent:
      NpcDef? landlord;
      for (final n in content.npcs) {
        if (n.dialogueKind == 'landlord' && n.linkedId == state.store.propertyId) {
          landlord = n;
          break;
        }
      }
      if (landlord != null) {
        return MailPayment(
          kind: kind,
          label: 'Kira ödemesi',
          amountKurus: amount,
          recipientName: landlord.name,
          recipientIban: IbanMath.recipientIban(landlord.id),
          recipientNpcId: landlord.id,
        );
      }
      return MailPayment(
        kind: kind,
        label: 'Kira ödemesi',
        amountKurus: amount,
        recipientName: 'Mülk Sahibi',
        recipientIban: IbanMath.recipientIban('kurum_kira'),
      );
    case MailPaymentKind.utilities:
      return MailPayment(
        kind: kind,
        label: 'Fatura ödemesi',
        amountKurus: amount,
        recipientName: 'Elektrik, Su, İnternet',
        recipientIban: IbanMath.recipientIban('kurum_fatura'),
      );
    case MailPaymentKind.wages:
      return MailPayment(
        kind: kind,
        label: 'Maaş ödemesi',
        amountKurus: amount,
        recipientName: 'Çalışan Maaşları',
        recipientIban: IbanMath.recipientIban('kurum_maas'),
      );
    case MailPaymentKind.bakery:
      return MailPayment(
        kind: kind,
        label: 'Fırın ödemesi',
        amountKurus: amount,
        recipientName: content.bakery.name,
        recipientIban: IbanMath.recipientIban('kurum_firin'),
      );
    case MailPaymentKind.other:
      return MailPayment(
        kind: kind,
        label: 'Diğer gider ödemesi',
        amountKurus: amount,
        recipientName: 'Diğer İşletme Giderleri',
        recipientIban: IbanMath.recipientIban('kurum_diger'),
      );
  }
}
