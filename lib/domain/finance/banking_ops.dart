import 'dart:math' as math;

import '../entities/banking.dart';
import '../entities/game_state.dart';
import 'ledger.dart';

/// Banka hesapları ve müşteri ilişkisi için ortak yardımcılar.
abstract final class BankingOps {
  static BankRelationship relationship(GameState state, String bankId) =>
      state.banking.relationships.putIfAbsent(bankId, () => BankRelationship(bankId: bankId));

  /// Vadesiz hesap yoksa açar; yeni açıldıysa true döner.
  static bool ensureAccount(GameState state, String bankId) {
    relationship(state, bankId);
    if (state.banking.demandBalances.containsKey(bankId)) return false;
    state.banking.demandBalances[bankId] = 0;
    return true;
  }

  static void addPoints(GameState state, String bankId, int delta) {
    final rel = relationship(state, bankId);
    rel.points = math.max(0, rel.points + delta);
  }

  /// Banka hesabına para girişi (kredi kullanımı, POS tahsilatı, mevduat dönüşü).
  /// Toplam likit nakit aynı işlemde artmış olmalıdır; bu yöntem yalnızca kırılımı günceller.
  static void creditDemand(GameState state, String bankId, int amountKurus) {
    if (amountKurus <= 0) return;
    relationship(state, bankId);
    state.banking.demandBalances[bankId] = (state.banking.demandBalances[bankId] ?? 0) + amountKurus;
  }

  static bool debitDemand(GameState state, String bankId, int amountKurus) {
    if (amountKurus <= 0) return true;
    final balance = state.banking.demandBalances[bankId] ?? 0;
    if (balance < amountKurus) return false;
    state.banking.demandBalances[bankId] = balance - amountKurus;
    return true;
  }

  /// Vadesiz hesaba serbest nakitten para yatırır (toplam nakit değişmez).
  static bool moveFreeCashToDemand(GameState state, String bankId, int amountKurus) {
    if (amountKurus <= 0) return true;
    if (LedgerMath.freeCash(state) < amountKurus) return false;
    relationship(state, bankId);
    state.banking.demandBalances[bankId] = (state.banking.demandBalances[bankId] ?? 0) + amountKurus;
    return true;
  }

  /// Vadesiz hesaptan serbest nakde çeker (toplam nakit değişmez).
  static bool moveDemandToFreeCash(GameState state, String bankId, int amountKurus) {
    if (amountKurus <= 0) return true;
    final balance = state.banking.demandBalances[bankId] ?? 0;
    if (balance < amountKurus) return false;
    state.banking.demandBalances[bankId] = balance - amountKurus;
    return true;
  }
}
