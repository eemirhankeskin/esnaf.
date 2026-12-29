import '../entities/finance.dart';
import '../entities/game_state.dart';

void pushMessage(
  GameState state, {
  required int maxInbox,
  required int day,
  required String category,
  required String severity,
  required String title,
  required String body,
  String target = 'none',
}) {
  state.inbox.insert(
    0,
    InboxMessage(
      id: state.allocateId('msg'),
      day: day,
      category: category,
      severity: severity,
      title: title,
      body: body,
      target: target,
    ),
  );
  if (state.inbox.length > maxInbox) {
    state.inbox.removeRange(maxInbox, state.inbox.length);
  }
}

/// Aynı bildirimi belirlenen bekleme süresinden önce tekrar üretmez.
bool emitOnce(
  GameState state, {
  required int currentDay,
  required int maxInbox,
  required String key,
  required int cooldownDays,
  required String category,
  required String severity,
  required String title,
  required String body,
  String target = 'none',
}) {
  final last = state.eventCooldowns[key];
  if (last != null && currentDay - last < cooldownDays) return false;
  state.eventCooldowns[key] = currentDay;
  pushMessage(
    state,
    maxInbox: maxInbox,
    day: currentDay,
    category: category,
    severity: severity,
    title: title,
    body: body,
    target: target,
  );
  return true;
}
