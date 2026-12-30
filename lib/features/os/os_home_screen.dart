import 'package:flutter/material.dart';

import '../../application/session/game_session.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/weather.dart';
import 'os_app_registry.dart';
import 'wallpapers.dart';

/// iOS tarzı ana ekran: duvar kâğıdı, durum çubuğu, yatay kaydırılan uygulama
/// sayfaları (1. sayfada 2x2 "Devam Et", 2. sayfada 2x2 hava durumu widget'ı)
/// ve sabit dock.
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
                        s.timeLabel,
                        key: const Key('status_bar_clock'),
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.text.withValues(alpha: 0.92)),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${upcoming.day} ${session.clock.monthLabel(upcoming)}',
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.text.withValues(alpha: 0.72)),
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
            if (s.finance.bankrupt)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: _BankruptBanner(onOpenSettings: () => widget.onOpenApp('settings')),
              ),
            // Uygulama sayfaları: iOS gibi kaydırınca otomatik sayfaya oturur.
            // "Devam Et" ve hava durumu widget'ları sayfayla birlikte kayar.
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                allowImplicitScrolling: true,
                physics: const PageScrollPhysics(parent: BouncingScrollPhysics()),
                onPageChanged: (i) => setState(() => _page = i),
                itemCount: osHomePages.length,
                itemBuilder: (context, pageIndex) {
                  final apps = osHomePages[pageIndex];
                  final Widget? leading = switch (pageIndex) {
                    0 => _AdvanceWidget(
                        busy: session.busy,
                        dateLabel: clock.upcomingShortDate(s.day),
                        onTap: session.busy ? null : widget.onAdvance,
                      ),
                    1 => _WeatherWidget(session: session),
                    _ => null,
                  };
                  return _OsHomePage(
                    apps: apps,
                    leading: leading,
                    badgeFor: _badgeFor,
                    onOpenApp: widget.onOpenApp,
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

/// Ana ekran sayfası: 4 sütunluk ızgarada 2x2 [leading] widget'ı ve uygulama
/// ikonlarını iOS yerleşimiyle dizer.
class _OsHomePage extends StatelessWidget {
  const _OsHomePage({
    required this.apps,
    required this.leading,
    required this.badgeFor,
    required this.onOpenApp,
  });

  final List<OsAppDef> apps;
  final Widget? leading;
  final int Function(OsAppDef app) badgeFor;
  final ValueChanged<String> onOpenApp;

  static const double _gap = 8;
  static const double _rowGap = 16;
  static const double _tileHeight = 86;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final cellW = (constraints.maxWidth - _gap * 3) / 4;
          Widget tile(int index) {
            if (index >= apps.length) return SizedBox(width: cellW, height: _tileHeight);
            final app = apps[index];
            return SizedBox(
              width: cellW,
              height: _tileHeight,
              child: _OsAppTile(app: app, badge: badgeFor(app), onTap: () => onOpenApp(app.id)),
            );
          }

          Widget row(List<int> indices) {
            return Row(
              children: [
                for (var i = 0; i < indices.length; i++) ...[
                  if (i > 0) const SizedBox(width: _gap),
                  tile(indices[i]),
                ],
              ],
            );
          }

          if (leading == null) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                row(const [0, 1, 2, 3]),
                const SizedBox(height: _rowGap),
                row(const [4, 5, 6, 7]),
                const SizedBox(height: _rowGap),
                row(const [8, 9, 10, 11]),
              ],
            );
          }

          final sideW = cellW * 2 + _gap;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: sideW, height: _tileHeight * 2 + _rowGap, child: leading),
                  const SizedBox(width: _gap),
                  Column(
                    children: [
                      row(const [0, 1]),
                      const SizedBox(height: _rowGap),
                      row(const [2, 3]),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: _rowGap),
              row(const [4, 5, 6, 7]),
            ],
          );
        },
      ),
    );
  }
}

/// 4 uygulama büyüklüğünde (2x2) iOS widget estetiğinde "Devam Et" kartı.
/// Sayfayla birlikte kayar; 2. sayfaya geçince ekrandan çıkar.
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
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Colors.white.withValues(alpha: 0.88), Colors.white.withValues(alpha: 0.62)],
          ),
          border: Border.all(color: Colors.white.withValues(alpha: 0.75)),
          boxShadow: const [BoxShadow(color: Color(0x1F35507A), blurRadius: 20, offset: Offset(0, 10))],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Positioned(right: -30, top: -34, child: Container(width: 108, height: 108, decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.primary.withValues(alpha: 0.07)))),
            Positioned(left: -34, bottom: -40, child: Container(width: 92, height: 92, decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFF7B61FF).withValues(alpha: 0.06)))),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(15),
                          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF2F6FED), Color(0xFF6C8CFF)]),
                          boxShadow: [BoxShadow(color: const Color(0xFF2F6FED).withValues(alpha: 0.34), blurRadius: 12, offset: const Offset(0, 6))],
                        ),
                        child: busy
                            ? const Padding(
                                padding: EdgeInsets.all(13),
                                child: CircularProgressIndicator(strokeWidth: 2.3, color: Colors.white),
                              )
                            : const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 27),
                      ),
                      const Spacer(),
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.85), shape: BoxShape.circle, boxShadow: const [BoxShadow(color: Color(0x1435507A), blurRadius: 8, offset: Offset(0, 3))]),
                        child: const Icon(Icons.arrow_forward_rounded, size: 16, color: AppColors.primary),
                      ),
                    ],
                  ),
                  const Spacer(),
                  const Text('Devam Et', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.text, height: 1.1)),
                  const SizedBox(height: 3),
                  Text(
                    'Günü ilerlet',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.text.withValues(alpha: 0.58)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(99)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.calendar_today_rounded, size: 10, color: AppColors.primary),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            dateLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.text.withValues(alpha: 0.75)),
                          ),
                        ),
                      ],
                    ),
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

/// 4 uygulama büyüklüğünde (2x2) hava durumu widget'ı (2. sayfa).
class _WeatherWidget extends StatelessWidget {
  const _WeatherWidget({required this.session});

  final GameSession session;

  @override
  Widget build(BuildContext context) {
    final state = session.state;
    final date = session.clock.dateForUpcoming(state.day);
    final info = weatherFor(date);
    final (icon, colors) = switch (info.kind) {
      WeatherKind.rainy => (Icons.water_drop_rounded, const [Color(0xFF4F7FC4), Color(0xFF8AAFE2)]),
      WeatherKind.cloudy => (Icons.wb_cloudy_rounded, const [Color(0xFF5F8FCB), Color(0xFF9DC1E9)]),
      WeatherKind.sunny => (Icons.wb_sunny_rounded, const [Color(0xFF2F8BE6), Color(0xFF7BC4F5)]),
      WeatherKind.windy => (Icons.air_rounded, const [Color(0xFF3D8FA3), Color(0xFF7FC4D0)]),
    };
    return Container(
      key: const Key('weather_widget'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
        boxShadow: const [BoxShadow(color: Color(0x2435507A), blurRadius: 18, offset: Offset(0, 9))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(right: -22, top: -24, child: Container(width: 84, height: 84, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.12)))),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, color: Colors.white, size: 24),
                  const Spacer(),
                  Text('Hava Durumu', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white.withValues(alpha: 0.88))),
                ],
              ),
              const Spacer(),
              Text('${info.highC}°', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: Colors.white, height: 1.0)),
              const SizedBox(height: 3),
              Text(
                info.description,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Colors.white.withValues(alpha: 0.96)),
              ),
              const SizedBox(height: 7),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(99)),
                child: Text(
                  'En düşük ${info.lowC}° · ${session.clock.shortDate(date)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600, color: Colors.white.withValues(alpha: 0.92)),
                ),
              ),
            ],
          ),
        ],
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
