import 'package:flutter/widgets.dart';

import '../../domain/finance/mail_payment.dart';

/// Uygulamalar arası geçiş için HomeShell tarafından kaydedilen yönlendirici.
/// Örneğin Sahibi.com'dan "Mesaj at" denince WhattApp uygulaması ilgili sohbetle açılır.
class OsRouter {
  static void Function(String appId, {String? chatNpcId})? _openApp;
  static PendingBankTransfer? _pendingTransfer;

  static bool get isReady => _openApp != null;

  static void register(void Function(String appId, {String? chatNpcId}) handler) {
    _openApp = handler;
  }

  static void unregister(void Function(String appId, {String? chatNpcId}) handler) {
    if (_openApp == handler) _openApp = null;
  }

  /// WhattApp uygulamasını belirtilen kişinin sohbetiyle açar.
  static void openChat(String npcId) => _openApp?.call('whatsapp', chatNpcId: npcId);

  /// Belirtilen uygulamayı ana ekrandan açar.
  static void openApp(String appId) => _openApp?.call(appId);

  /// Banka uygulamasını önceden doldurulmuş transfer alt kartıyla açar.
  static void openBankTransfer(PendingBankTransfer transfer) {
    _pendingTransfer = transfer;
    _openApp?.call(transfer.bankId);
  }

  /// Açılan banka uygulamasına bekleyen transferi verir (bir kez tüketir).
  static PendingBankTransfer? takePendingTransfer(String bankId) {
    final transfer = _pendingTransfer;
    _pendingTransfer = null;
    if (transfer == null || transfer.bankId != bankId) return null;
    return transfer;
  }
}

/// Açık uygulamanın kimliğini alt widget'lara bildirir. WhattApp içindeki
/// sohbetler doğrudan açılırken diğer uygulamalardan WhattApp'a yönlendirme yapılır.
class OsAppScope extends InheritedWidget {
  const OsAppScope({super.key, required this.appId, required super.child});

  final String appId;

  static String? of(BuildContext context) => context.getInheritedWidgetOfExactType<OsAppScope>()?.appId;

  @override
  bool updateShouldNotify(OsAppScope oldWidget) => oldWidget.appId != appId;
}
