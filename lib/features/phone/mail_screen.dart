import 'package:flutter/material.dart';

import '../../application/session/game_session.dart';
import '../inbox/inbox_screen.dart';
import '../modules/reports_screen.dart';
import '../shared/soft_widgets.dart';

/// Mail uygulaması: "Bildirimler" (eski Gelen Kutusu) ve "Raporlar" bölümleri.
class MailScreen extends StatelessWidget {
  const MailScreen({
    super.key,
    required this.session,
    required this.onOpenTarget,
    required this.modeNotifier,
  });

  final GameSession session;
  final ValueChanged<String> onOpenTarget;

  /// 0 = bildirimler, 1 = raporlar. Derin bağlantılar bu notifier üzerinden sekme açar.
  final ValueNotifier<int> modeNotifier;

  @override
  Widget build(BuildContext context) {
    final unread = session.state.inbox.where((m) => !m.read).length;
    return ValueListenableBuilder<int>(
      valueListenable: modeNotifier,
      builder: (context, mode, _) {
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: SegmentedPills(
                labels: [unread > 0 ? 'Bildirimler ($unread)' : 'Bildirimler', 'Raporlar'],
                selectedIndex: mode,
                onChanged: (i) => modeNotifier.value = i,
              ),
            ),
            Expanded(
              child: mode == 1
                  ? const ReportsScreen(embedded: true)
                  : InboxScreen(session: session, onOpenTarget: onOpenTarget),
            ),
          ],
        );
      },
    );
  }
}
