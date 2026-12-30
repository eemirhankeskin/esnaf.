import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// iOS benzeri uygulama çerçevesi: renkli durum çubuğu + uygulama başlığı, içerik ve
/// altta ana ekrana dönüş için tutamaç (home indicator).
class PhoneAppFrame extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final navigator = Navigator.of(context);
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
                        if ((d.primaryVelocity ?? 0) > 120) onOpenNotifications!();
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
                  width: 130,
                  height: 5,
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
