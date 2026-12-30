import 'package:flutter/material.dart';

import '../../application/session/game_session.dart';
import '../../core/theme/app_theme.dart';
import 'os_app_registry.dart';
import 'wallpapers.dart';

/// iOS tarzı ana ekran: duvar kâğıdı, durum çubuğu, uygulama widget'ı görünümünde
/// "Devam Et", yatay kaydırılan uygulama sayfaları (otomatik sayfa geçişi) ve sabit dock.
class OsHomeScreen extends StatefulWidget {
  const OsHomeScreen({
    super.key,
    required this.session,
    required this.onOpenApp,
    required this.onAdvance,
    required this.onOpenNotifications,
  });

  final GameSession session;
  final ValueChanged<String> onOpenApp;
  final VoidCallback onAdvance;
  final VoidCallback onOpenNotifications;

  @override
  State<OsHomeScreen> createState() => _OsHomeScreenState();
}

class _OsHomeScreenState extends State<OsHomeScreen> {
  late final PageController _pageController = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goToPage(int index) {
    if (!_pageController.hasClients) return;
    _pageController.animateToPage(index, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
  }

  int _badgeFor(OsAppDef app) {
    final s = widget.session.state;
    switch (app.badge) {
      case OsBadgeKind.none:
        return 0;
      case OsBadgeKind.mail:
        return s.inbox.where((m) => !m.read).length;
      case OsBadgeKind.whatsapp:
        return s.social.totalUnreadMessages;
      case OsBadgeKind.bank:
        return s.finance.loans.where((l) => l.bankId == app.id && (l.wasLate || l.nextDueDay <= s.day + 1)).length;
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final s = session.state;
    final clock = session.clock;
    final upcoming = clock.dateForUpcoming(s.day);

    return WallpaperView(
      wallpaperId: s.phone.wallpaperId,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // Durum çubuğu: aşağı çekince bildirim merkezi açılır.
            GestureDetector(
              key: const Key('notification_center_handle'),
              behavior: HitTestBehavior.opaque,
              onVerticalDragEnd: (d) {
                if ((d.primaryVelocity ?? 0) > 80) widget.onOpenNotifications();
              },
              child: SizedBox(
                height: 28,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    children: [
                      Text(
                        '${upcoming.day} ${session.clock.monthLabel(upcoming)}',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.text.withValues(alpha: 0.85)),
                      ),
                      const Spacer(),
                      Icon(Icons.signal_cellular_alt_rounded, size: 13, color: AppColors.text.withValues(alpha: 0.8)),
                      const SizedBox(width: 4),
                      Icon(Icons.wifi_rounded, size: 13, color: AppColors.text.withValues(alpha: 0.8)),
                      const SizedBox(width: 4),
                      Icon(Icons.battery_full_rounded, size: 15, color: AppColors.text.withValues(alpha: 0.8)),
                    ],
                  ),
                ),
              ),
            ),
            // Uygulama widget'ı görünümünde "Devam Et"
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              child: _AdvanceWidget(
                busy: session.busy,
                dateLabel: clock.upcomingShortDate(s.day),
                onTap: session.busy ? null : widget.onAdvance,
              ),
            ),
            if (s.finance.bankrupt)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: _BankruptBanner(onOpenSettings: () => widget.onOpenApp('settings')),
              ),
            // Uygulama sayfaları: iOS gibi kaydırınca otomatik sayfaya oturur.
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                allowImplicitScrolling: true,
                physics: const PageScrollPhysics(parent: BouncingScrollPhysics()),
                onPageChanged: (i) => setState(() => _page = i),
                itemCount: osHomePages.length,
                itemBuilder: (context, pageIndex) {
                  final apps = osHomePages[pageIndex];
                  return GridView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: apps.length,
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 4,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 16,
                      mainAxisExtent: 86,
                    ),
                    itemBuilder: (context, index) {
                      final app = apps[index];
                      return _OsAppTile(app: app, badge: _badgeFor(app), onTap: () => widget.onOpenApp(app.id));
                    },
                  );
                },
              ),
            ),
            // Sayfa noktaları
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < osHomePages.length; i++)
                  GestureDetector(
                    key: Key('home_page_dot_$i'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _goToPage(i),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        width: i == _page ? 18 : 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: AppColors.text.withValues(alpha: i == _page ? 0.62 : 0.25),
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            // Dock
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.42),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.5)),
                ),
                child: Row(
                  children: [
                    for (final app in osDockApps)
                      Expanded(child: _DockAppTile(app: app, badge: _badgeFor(app), onTap: () => widget.onOpenApp(app.id))),
                  ],
                ),
              ),
            ),
            // Ana ekran göstergesi
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 6),
              child: Container(
                key: const Key('phone_home_button'),
                width: 130,
                height: 5,
                decoration: BoxDecoration(color: AppColors.text.withValues(alpha: 0.3), borderRadius: BorderRadius.circular(99)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// iOS widget estetiğinde "Devam Et" kartı: yumuşak cam zemin, renkli ikon
/// kutusu, başlık/alt başlık ve sağda ilerleme oku.
class _AdvanceWidget extends StatelessWidget {
  const _AdvanceWidget({required this.busy, required this.dateLabel, required this.onTap});

  final bool busy;
  final String dateLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: const Key('advance_day_button'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 84,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Colors.white.withValues(alpha: 0.86), Colors.white.withValues(alpha: 0.62)],
          ),
          border: Border.all(color: Colors.white.withValues(alpha: 0.75)),
          boxShadow: const [BoxShadow(color: Color(0x1F35507A), blurRadius: 20, offset: Offset(0, 10))],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Positioned(right: -26, top: -30, child: Container(width: 104, height: 104, decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.primary.withValues(alpha: 0.07)))),
            Positioned(right: 34, bottom: -38, child: Container(width: 84, height: 84, decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFF7B61FF).withValues(alpha: 0.06)))),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Row(
                children: [
                  Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF2F6FED), Color(0xFF6C8CFF)]),
                      boxShadow: [BoxShadow(color: const Color(0xFF2F6FED).withValues(alpha: 0.34), blurRadius: 12, offset: const Offset(0, 6))],
                    ),
                    child: busy
                        ? const Padding(
                            padding: EdgeInsets.all(17),
                            child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                          )
                        : const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 30),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Devam Et', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.text, height: 1.1)),
                        const SizedBox(height: 4),
                        Text(
                          'Günü ilerlet · $dateLabel',
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.text.withValues(alpha: 0.58)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.85), shape: BoxShape.circle, boxShadow: const [BoxShadow(color: Color(0x1435507A), blurRadius: 8, offset: Offset(0, 3))]),
                    child: const Icon(Icons.arrow_forward_rounded, size: 18, color: AppColors.primary),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BankruptBanner extends StatelessWidget {
  const _BankruptBanner({required this.onOpenSettings});

  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onOpenSettings,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFFBE5E7).withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFF3C4C8)),
        ),
        child: Row(
          children: [
            const Icon(Icons.gpp_bad_outlined, color: AppColors.danger, size: 20),
            const SizedBox(width: 9),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('İşletme iflas etti', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.danger)),
                  Text('Bu kayıtta yeni gün ilerletilemez. Ayarlar uygulamasından yeni bir oyun başlatabilirsin.', style: TextStyle(fontSize: 11, height: 1.3, color: Color(0xFF9B3B42))),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, size: 19, color: AppColors.danger),
          ],
        ),
      ),
    );
  }
}

class _OsAppTile extends StatelessWidget {
  const _OsAppTile({required this.app, required this.badge, required this.onTap});
  final OsAppDef app;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: Key('app_icon_${app.id}'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        children: [
          _IconBox(app: app, badge: badge, size: 56, radius: 17),
          const SizedBox(height: 6),
          Text(
            app.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.text, height: 1.1),
          ),
        ],
      ),
    );
  }
}

class _DockAppTile extends StatelessWidget {
  const _DockAppTile({required this.app, required this.badge, required this.onTap});
  final OsAppDef app;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: Key('dock_app_${app.id}'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Center(child: _IconBox(app: app, badge: badge, size: 52, radius: 16)),
    );
  }
}

class _IconBox extends StatelessWidget {
  const _IconBox({required this.app, required this.badge, required this.size, required this.radius});
  final OsAppDef app;
  final int badge;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: app.background,
            borderRadius: BorderRadius.circular(radius),
            boxShadow: const [BoxShadow(color: Color(0x1A506B8F), blurRadius: 10, offset: Offset(0, 5))],
          ),
          child: Icon(app.icon, size: size * 0.48, color: app.foreground),
        ),
        if (badge > 0)
          Positioned(
            right: -5,
            top: -5,
            child: Container(
              constraints: const BoxConstraints(minWidth: 19, minHeight: 19),
              padding: const EdgeInsets.symmetric(horizontal: 5),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.danger,
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: Colors.white, width: 1.6),
              ),
              child: Text(
                badge > 9 ? '9+' : '$badge',
                style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Colors.white, height: 1.0),
              ),
            ),
          ),
      ],
    );
  }
}
