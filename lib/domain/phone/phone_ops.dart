import '../entities/game_state.dart';
import '../entities/phone.dart';

/// Telefon bildirimleri için ortak yardımcılar.
abstract final class PhoneOps {
  static const int maxNotifications = 60;

  /// Bildirim merkezine yeni bildirim ekler (en yeni başta).
  static PhoneNotification pushNotification(
    GameState state, {
    required String appId,
    required String title,
    required String body,
  }) {
    final notification = PhoneNotification(
      id: state.allocateId('notif'),
      appId: appId,
      title: title,
      body: body,
      day: state.currentDayNumber,
    );
    state.phone.notifications.insert(0, notification);
    if (state.phone.notifications.length > maxNotifications) {
      state.phone.notifications.removeRange(maxNotifications, state.phone.notifications.length);
    }
    return notification;
  }
}
