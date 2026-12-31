import 'dart:async';
import 'dart:math' as math;

import '../../domain/content/content_models.dart';
import '../../domain/entities/game_state.dart';
import 'os_banner.dart' show kOsBannerVisibleDuration;

/// Yeni gün ilerlediğinde oluşan bir bildirimin balon içeriği.
class BannerNotice {
  const BannerNotice({required this.appId, required this.title, required this.body, this.chatNpcId});

  final String appId;
  final String title;
  final String body;

  /// WhattApp mesaj bildirimiyse açılacak sohbetin NPC kimliği.
  final String? chatNpcId;
}

/// Yeni günün tüm mail, banka/para, mesaj ve telefon bildirimlerini
/// gerçek zamanlı 2 dakikalık pencerede rastgele aralıklarla sıraya koyar.
class NotificationDelivery {
  NotificationDelivery({
    required this.onNotice,
    this.window = const Duration(minutes: 2),
    this.minDelay = const Duration(seconds: 2),
    this.gap = const Duration(seconds: 6),
    this.bannerDuration = kOsBannerVisibleDuration,
    math.Random? random,
  }) : _random = random ?? math.Random();

  final void Function(BannerNotice notice) onNotice;
  final Duration window;
  final Duration minDelay;
  final Duration gap;
  final Duration bannerDuration;
  final math.Random _random;

  Timer? _timer;
  List<BannerNotice> _queue = const [];
  List<int> _dueMillis = const [];
  int _index = 0;
  int _lastDue = 0;

  bool get isActive => _timer != null;

  /// Yeni günün bildirimlerini planlar; önceki günden kalan bekleyenleri iptal eder.
  void scheduleAll(List<BannerNotice> notices) {
    cancel();
    if (notices.isEmpty) return;
    _queue = List.unmodifiable(notices);
    _dueMillis = _buildSchedule(_queue.length);
    _index = 0;
    _lastDue = 0;
    _armNext();
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
    _queue = const [];
    _dueMillis = const [];
    _index = 0;
    _lastDue = 0;
  }

  /// Bekleyen bildirimlerden koşulu sağlayanları çıkarır (ör. cevaplanan aramanın
  /// cevapsız balonu). Kalanlar kalan süreyle yeniden planlanır.
  void dropWhere(bool Function(BannerNotice notice) test) {
    if (_queue.isEmpty) return;
    final remaining = <BannerNotice>[];
    for (var i = _index; i < _queue.length; i++) {
      if (!test(_queue[i])) remaining.add(_queue[i]);
    }
    cancel();
    if (remaining.isNotEmpty) scheduleAll(remaining);
  }

  List<int> _buildSchedule(int count) {
    final windowMs = window.inMilliseconds;
    final minMs = math.min(minDelay.inMilliseconds, windowMs);
    final bannerMs = bannerDuration.inMilliseconds;
    final latest = math.max(minMs, windowMs - bannerMs);
    final available = latest - minMs;
    final rawGap = gap.inMilliseconds;
    final effectiveGap = count > 1 ? math.min(rawGap, available ~/ (count - 1)) : 0;

    final due = <int>[];
    var earliest = minMs;
    for (var i = 0; i < count; i++) {
      final remaining = count - 1 - i;
      final maxForThis = latest - remaining * effectiveGap;
      if (maxForThis <= earliest) {
        due.add(earliest.clamp(minMs, latest));
        earliest = due.last + effectiveGap;
      } else {
        final at = earliest + _random.nextInt(maxForThis - earliest + 1);
        due.add(at);
        earliest = at + effectiveGap;
      }
    }
    return due;
  }

  void _armNext() {
    if (_index >= _queue.length) {
      _timer = null;
      return;
    }
    final waitMs = math.max(0, _dueMillis[_index] - _lastDue);
    _timer = Timer(Duration(milliseconds: waitMs), () {
      _timer = null;
      if (_index >= _queue.length) return;
      final notice = _queue[_index];
      _lastDue = _dueMillis[_index];
      _index++;
      onNotice(notice);
      _armNext();
    });
  }
}

/// Gün ilerlediğinde durumda yeni oluşan telefon bildirimleri, gelen mesajlar
/// ve gelen kutusu maillerini kronolojik sırayla toplar.
List<BannerNotice> collectNewDayNotices({
  required GameState before,
  required GameState after,
  required GameContent content,
}) {
  final notices = <BannerNotice>[];

  final prevNotifIds = before.phone.notifications.map((n) => n.id).toSet();
  for (final n in after.phone.notifications.reversed) {
    if (prevNotifIds.contains(n.id)) continue;
    notices.add(BannerNotice(appId: n.appId, title: n.title, body: n.body));
  }

  final prevMessageIds = before.social.messages.map((m) => m.id).toSet();
  for (final m in after.social.messages) {
    if (prevMessageIds.contains(m.id) || m.fromPlayer) continue;
    final npc = content.npcOrUniverse(m.npcId);
    if (npc == null) continue;
    notices.add(BannerNotice(appId: 'whatsapp', title: npc.name, body: m.text, chatNpcId: m.npcId));
  }

  final prevInboxIds = before.inbox.map((m) => m.id).toSet();
  for (final m in after.inbox.reversed) {
    if (prevInboxIds.contains(m.id)) continue;
    notices.add(BannerNotice(appId: 'mail', title: m.title, body: m.body));
  }

  return notices;
}
