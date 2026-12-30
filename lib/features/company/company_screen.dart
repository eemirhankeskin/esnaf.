import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../core/theme/app_theme.dart';
import '../dashboard/dashboard_screen.dart';
import '../modules/modules_screen.dart';
import '../shared/soft_widgets.dart';

/// Şirket sekmesi: kurulmadan önce şirket kurulum ekranı, sonra "Özet" ve
/// "Modüller" görünümleri.
class CompanyScreen extends ConsumerStatefulWidget {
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
  ConsumerState<CompanyScreen> createState() => _CompanyScreenState();
}

class _CompanyScreenState extends ConsumerState<CompanyScreen> {
  final TextEditingController _nameCtrl = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (_busy) return;
    setState(() => _busy = true);
    final result = await ref.read(gameSessionProvider.notifier).startBusiness(_nameCtrl.text);
    if (!mounted) return;
    setState(() => _busy = false);
    showAppSnack(context, result.message, error: !result.ok);
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull ?? widget.session;
    if (!session.state.businessStarted) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 30),
        children: [
          SoftCard(
            color: const Color(0xFF5B5BD6),
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
                  child: const Icon(Icons.apartment_rounded, color: Colors.white, size: 26),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Şirketini kur', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Colors.white)),
                      SizedBox(height: 3),
                      Text('Henüz bir işletmen yok. Önce NetWork. ile çalışıp sermaye biriktirebilir, ardından kendi şirketini kurabilirsin.', style: TextStyle(fontSize: 11, color: Colors.white70, height: 1.35)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SoftCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Şirket adı', style: AppText.label),
                const SizedBox(height: 6),
                TextField(
                  key: const Key('business_name_field'),
                  controller: _nameCtrl,
                  decoration: const InputDecoration(hintText: 'Ör. Yıldız Market'),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Şirket kurulduğunda mevcut dükkân kirası, personel maaşı, fırın ve satış döngüsü devreye girer. Bankada yeterli nakit ve düzenli gelir olmadan kurmak risklidir.',
                  style: AppText.small,
                ),
                const SizedBox(height: 14),
                SoftButton(
                  key: const Key('business_start_button'),
                  label: 'Şirketi Kur',
                  icon: Icons.business_center_rounded,
                  busy: _busy,
                  onPressed: _busy ? null : _start,
                  expand: true,
                ),
              ],
            ),
          ),
        ],
      );
    }
    return ValueListenableBuilder<int>(
      valueListenable: widget.viewNotifier,
      builder: (context, view, _) {
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: SegmentedPills(
                labels: const ['Özet', 'Modüller'],
                selectedIndex: view,
                onChanged: (i) => widget.viewNotifier.value = i,
              ),
            ),
            Expanded(
              child: view == 0
                  ? DashboardScreen(session: session, onOpenInbox: widget.onOpenInbox, onOpenTarget: widget.onOpenTarget)
                  : ModulesScreen(session: session, onOpen: widget.onOpenTarget),
            ),
          ],
        );
      },
    );
  }
}
