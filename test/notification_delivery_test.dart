import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/features/os/notification_delivery.dart';

void main() {
  testWidgets('NotificationDelivery: hemen göstermez, 2 dakikada aralıklı ve eksiksiz gösterir', (tester) async {
    final shown = <String>[];
    final shownAtSecond = <int>[];
    final delivery = NotificationDelivery(
      onNotice: (n) => shown.add(n.title),
      window: const Duration(minutes: 2),
      minDelay: const Duration(seconds: 2),
      gap: const Duration(seconds: 4),
      bannerDuration: const Duration(milliseconds: 2400),
      random: math.Random(42),
    );

    delivery.scheduleAll([
      for (var i = 0; i < 5; i++) BannerNotice(appId: 'mail', title: 'Bildirim $i', body: 'Gövde $i'),
    ]);
    await tester.pump(const Duration(seconds: 1));
    expect(shown, isEmpty, reason: 'Gün ilerler ilerlemez balon düşmez');

    var lastCount = 0;
    for (var second = 1; second <= 120; second++) {
      await tester.pump(const Duration(seconds: 1));
      if (shown.length > lastCount) {
        shownAtSecond.add(second);
        lastCount = shown.length;
      }
    }
    expect(shown, hasLength(5));
    expect(shown.toSet(), hasLength(5));
    expect(shownAtSecond.last, lessThanOrEqualTo(120));
    for (var i = 1; i < shownAtSecond.length; i++) {
      expect(shownAtSecond[i] - shownAtSecond[i - 1], greaterThanOrEqualTo(3));
    }

    // Yeni gün planı önceki bekleyenleri iptal eder.
    shown.clear();
    delivery.scheduleAll([
      const BannerNotice(appId: 'bank_tarim', title: 'Yeni gün', body: 'Yeni bildirim'),
    ]);
    await tester.pump(const Duration(seconds: 121));
    expect(shown, ['Yeni gün']);
    await tester.pump(const Duration(seconds: 1));
    expect(delivery.isActive, isFalse);
  });
}
