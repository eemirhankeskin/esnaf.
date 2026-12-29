import 'package:flutter/material.dart';

import '../../application/session/game_session.dart';
import '../dashboard/dashboard_screen.dart';
import '../modules/modules_screen.dart';
import '../shared/soft_widgets.dart';

/// Şirket sekmesi: "Özet" (eski Ana ekranı) ve "Modüller" (şirket, personel, binalar,
/// yönetim, raporlar, kayıtlar) görünümlerini tek sekmede toplar.
class CompanyScreen extends StatelessWidget {
  const CompanyScreen({
    super.key,
    required this.session,
    required this.onOpenInbox,
    required this.onOpenTarget,
    required this.viewNotifier,
  });

  final GameSession session;
  final VoidCallback onOpenInbox;
  final ValueChanged<String> onOpenTarget;

  /// 0 = özet, 1 = modüller. HomeShell bazı hedeflerde 1'e çeker.
  final ValueNotifier<int> viewNotifier;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: viewNotifier,
      builder: (context, view, _) {
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: SegmentedPills(
                labels: const ['Özet', 'Modüller'],
                selectedIndex: view,
                onChanged: (i) => viewNotifier.value = i,
              ),
            ),
            Expanded(
              child: view == 0
                  ? DashboardScreen(session: session, onOpenInbox: onOpenInbox, onOpenTarget: onOpenTarget)
                  : ModulesScreen(session: session, onOpen: onOpenTarget),
            ),
          ],
        );
      },
    );
  }
}
