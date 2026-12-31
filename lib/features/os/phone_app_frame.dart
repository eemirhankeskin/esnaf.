import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/providers.dart';
import '../../application/session/time_flow.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/commands/time_commands.dart';

/// iOS benzeri uygulama çerçevesi: renkli durum çubuğu + uygulama başlığı, içerik ve
/// altta ana ekrana dönüş için tutamaç (home indicator).
class PhoneAppFrame extends ConsumerWidget {
  const PhoneAppFrame({
    super.key,
    required this.title,
    required this.headerColor,
    required this.body,
    this.headerForeground = Colors.white,
    this.trailing,
    this.backgroundColor = AppColors.bgTop,
    this.onBack,
    this.onOpenNotifications,
  });

  final String title;
  final Color headerColor;
  final Color headerForeground;
  final Widget body;
  final Widget? trailing;
  final Color backgroundColor;
  final VoidCallback? onBack;
  final VoidCallback? onOpenNotifications;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final navigator = Navigator.of(context);
    final session = ref.watch(gameSessionProvider).valueOrNull;
    final timeLabel = session?.state.dateTimeLabel ?? '1 Ocak · 09:00';
    final time = session?.state.time;
    final inAction = time != null && time.isAction;
    final speed = ref.watch(timeSpeedProvider);
    final traveling = time?.activeActionId?.startsWith('travel:') ?? false;
    final actionSpeedLabel = timeSpeedLabel(traveling ? TimeCommands.actionSpeed : speed);
    void goBack() {
      if (onBack != null) {
        onBack!();
      } else if (navigator.canPop()) {
        navigator.pop();
      }
    }

    void goHome() => navigator.popUntil((route) => route.isFirst);

    final statusBar = SizedBox(
      height: 24,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          children: [
            Text(
              timeLabel,
              key: const Key('status_bar_clock'),
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: headerForeground.withValues(alpha: 0.95)),
            ),
            if (inAction) ...[
              const SizedBox(width: 8),
              Flexible(
                child: Container(
                  key: const Key('time_action_chip'),
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: headerForeground.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '$actionSpeedLabel · ${time.actionLabel} · ${time.remainingActionMinutes} dk',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: headerForeground.withValues(alpha: 0.95)),
                  ),
                ),
              ),
            ],
            const Spacer(),
            Icon(Icons.wifi_rounded, size: 14, color: headerForeground.withValues(alpha: 0.9)),
            const SizedBox(width: 5),
            Icon(Icons.battery_full_rounded, size: 16, color: headerForeground.withValues(alpha: 0.9)),
          ],
        ),
      ),
    );

    return Scaffold(
      backgroundColor: backgroundColor,
      body: Column(
        children: [
          Container(
            color: headerColor,
            child: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  if (onOpenNotifications != null)
                    GestureDetector(
                      key: const Key('notification_center_handle'),
                      behavior: HitTestBehavior.opaque,
                      onVerticalDragEnd: (d) {
                        if ((d.primaryVelocity ?? 0) > 80) onOpenNotifications!();
                      },
                      child: statusBar,
                    )
                  else
                    statusBar,
                  SizedBox(
                    height: 46,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Row(
                        children: [
                          IconButton(
                            key: const Key('app_back_button'),
                            onPressed: goBack,
                            icon: Icon(Icons.arrow_back_ios_new_rounded, size: 20, color: headerForeground),
                            tooltip: 'Geri',
                          ),
                          Expanded(
                            child: Text(
                              title,
                              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: headerForeground),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          ?trailing,
                          const SizedBox(width: 6),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(child: body),
        ],
      ),
      bottomNavigationBar: Container(
        color: backgroundColor,
        child: SafeArea(
          top: false,
          child: GestureDetector(
            key: const Key('phone_home_button'),
            behavior: HitTestBehavior.opaque,
            onTap: goHome,
            child: SizedBox(
              height: 26,
              child: Center(
                child: Container(
                  width: 132,
                  height: 7,
                  decoration: BoxDecoration(color: AppColors.text.withValues(alpha: 0.32), borderRadius: BorderRadius.circular(99)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
