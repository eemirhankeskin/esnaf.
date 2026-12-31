import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../application/session/time_flow.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/entities/game_time.dart';
import '../../domain/entities/os_layout.dart';
import '../../domain/weather.dart';
import '../shared/soft_widgets.dart';
import 'os_app_registry.dart';
import 'wallpapers.dart';

/// iOS tarzı ana ekran: duvar kâğıdı, durum çubuğu, 4x4 ızgaralı uygulama
/// sayfaları, sabit dock ve uzun basıp sürükleyerek taşınabilen simgeler.
class OsHomeScreen extends ConsumerStatefulWidget {
  const OsHomeScreen({
    super.key,
    required this.session,
    required this.onOpenApp,
    required this.onOpenNotifications,
  });

  final GameSession session;
  final ValueChanged<String> onOpenApp;
  final VoidCallback onOpenNotifications;

  @override
  ConsumerState<OsHomeScreen> createState() => _OsHomeScreenState();
}

class _OsHomeScreenState extends ConsumerState<OsHomeScreen> {
  late final PageController _pageController = PageController();
  int _page = 0;
  int? _dragAutoPage;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goToPage(int index) {
    if (!_pageController.hasClients) return;
    _pageController.animateToPage(index, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
  }

  void _onDragUpdate(DragUpdateDetails details, int pages) {
    final width = MediaQuery.sizeOf(context).width;
    final x = details.globalPosition.dx;
    int? target;
    if (x < 36 && _page > 0) target = _page - 1;
    if (x > width - 36 && _page < pages - 1) target = _page + 1;
    if (target == null || _dragAutoPage == target) return;
    _dragAutoPage = target;
    _pageController
        .animateToPage(target, duration: const Duration(milliseconds: 240), curve: Curves.easeOutCubic)
        .whenComplete(() => _dragAutoPage = null);
  }

  Future<void> _dropItem(String key, int page, int col, int row) async {
    final result = await ref.read(gameSessionProvider.notifier).moveHomeItem(key: key, page: page, col: col, row: row);
    if (!mounted) return;
    if (!result.ok) {
      showAppSnack(context, result.message.isEmpty ? 'Buraya taşınamaz.' : result.message, error: true);
    }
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
    final time = s.time;
    final layout = s.phone.layout;
    final pages = layout.pageCount;
    final speed = ref.watch(timeSpeedProvider);
    final traveling = time.activeActionId?.startsWith('travel:') ?? false;
    final actionSpeedLabel = timeSpeedLabel(traveling ? 60 : speed);

    return WallpaperView(
      wallpaperId: s.phone.wallpaperId,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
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
                        s.dateTimeLabel,
                        key: const Key('status_bar_clock'),
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.text.withValues(alpha: 0.92)),
                      ),
                      if (time.isAction) ...[
                        const SizedBox(width: 6),
                        Flexible(
                          child: Container(
                            key: const Key('time_action_chip'),
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: AppColors.text.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              '$actionSpeedLabel · ${time.actionLabel}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: AppColors.text.withValues(alpha: 0.82)),
                            ),
                          ),
                        ),
                      ],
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
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                allowImplicitScrolling: false,
                physics: const PageScrollPhysics(parent: BouncingScrollPhysics()),
                onPageChanged: (i) => setState(() => _page = i),
                itemCount: pages,
                itemBuilder: (context, pageIndex) => _HomeGridPage(
                  key: ValueKey('home_page_grid_$pageIndex'),
                  pageIndex: pageIndex,
                  session: session,
                  items: layout.items.where((i) => i.page == pageIndex).toList(),
                  badgeFor: _badgeFor,
                  onOpenApp: widget.onOpenApp,
                  onDropItem: _dropItem,
                  onDragUpdate: (d) => _onDragUpdate(d, pages),
                  onDragEnd: () => _dragAutoPage = null,
                ),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < pages; i++)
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
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 6),
              child: GestureDetector(
                key: const Key('phone_home_button'),
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(context).popUntil((r) => r.isFirst),
                child: Container(
                  width: 132,
                  height: 7,
                  decoration: BoxDecoration(color: AppColors.text.withValues(alpha: 0.3), borderRadius: BorderRadius.circular(99)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeGridPage extends StatelessWidget {
  const _HomeGridPage({
    super.key,
    required this.pageIndex,
    required this.session,
    required this.items,
    required this.badgeFor,
    required this.onOpenApp,
    required this.onDropItem,
    required this.onDragUpdate,
    required this.onDragEnd,
  });

  final int pageIndex;
  final GameSession session;
  final List<OsHomeItem> items;
  final int Function(OsAppDef) badgeFor;
  final ValueChanged<String> onOpenApp;
  final Future<void> Function(String key, int page, int col, int row) onDropItem;
  final ValueChanged<DragUpdateDetails> onDragUpdate;
  final VoidCallback onDragEnd;

  static const double _gap = 8;
  static const double _rowGap = 16;
  static const double _cellH = 86;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
      child: Builder(
        builder: (pageContext) {
          return LayoutBuilder(
            builder: (context, constraints) {
              final cellW = (constraints.maxWidth - _gap * 3) / 4;
              final stackHeight = _cellH * 4 + _rowGap * 3;
              return SingleChildScrollView(
                physics: const NeverScrollableScrollPhysics(),
                child: SizedBox(
                height: stackHeight,
                child: DragTarget<String>(
                  onWillAcceptWithDetails: (d) => true,
                  onAcceptWithDetails: (details) {
                    final box = pageContext.findRenderObject() as RenderBox?;
                    if (box == null) return;
                    final local = box.globalToLocal(details.offset);
                    final rawCol = (local.dx / (cellW + _gap)).floor();
                    final rawRow = (local.dy / (_cellH + _rowGap)).floor();
                    final col = rawCol.clamp(0, 3);
                    final row = rawRow.clamp(0, 3);
                    onDropItem(details.data, pageIndex, col, row);
                  },
                  builder: (context, candidates, rejected) {
                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        for (final item in items)
                          Positioned(
                            left: item.col * (cellW + _gap),
                            top: item.row * (_cellH + _rowGap),
                            width: item.w * cellW + (item.w - 1) * _gap,
                            height: item.h * _cellH + (item.h - 1) * _rowGap,
                            child: _buildItem(context, item, cellW),
                          ),
                      ],
                    );
                  },
                ),
              ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildItem(BuildContext context, OsHomeItem item, double cellW) {
    if (item.kind == 'widget') {
      if (item.refId == 'day') {
        final widget = _TimeWidget(
          busy: session.busy,
          dateLabel: session.clock.upcomingShortDate(session.state.time.dayIndex),
          time: session.state.time,
        );
        return _draggable(context, item, cellW, widget, allowDrag: true);
      }
      if (item.refId == 'weather') {
        final widget = _WeatherWidget(session: session);
        return _draggable(context, item, cellW, widget, allowDrag: true);
      }
      return const SizedBox.shrink();
    }
    final app = osAppById(item.refId);
    if (app == null) return const SizedBox.shrink();
    final tile = _OsAppTile(app: app, badge: badgeFor(app), onTap: () => onOpenApp(app.id));
    return _draggable(context, item, cellW, tile, allowDrag: true);
  }

  Widget _draggable(BuildContext context, OsHomeItem item, double cellW, Widget child, {required bool allowDrag}) {
    if (!allowDrag) return child;
    final feedbackWidth = item.w * cellW + (item.w - 1) * _gap;
    final feedbackHeight = item.h * _cellH + (item.h - 1) * _rowGap;
    return LongPressDraggable<String>(
      data: item.key,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      onDragUpdate: onDragUpdate,
      onDragEnd: (_) => onDragEnd(),
      onDraggableCanceled: (_, _) => onDragEnd(),
      feedback: Material(
        color: Colors.transparent,
        child: SizedBox(
          width: feedbackWidth,
          height: feedbackHeight,
          child: Opacity(opacity: 0.82, child: IgnorePointer(child: child)),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.25, child: child),
      child: child,
    );
  }
}

class _TimeWidget extends ConsumerWidget {
  const _TimeWidget({required this.busy, required this.dateLabel, required this.time});

  final bool busy;
  final String dateLabel;
  final GameTimeState time;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final speed = ref.watch(timeSpeedProvider);
    final inAction = time.isAction;
    return Container(
      key: const Key('time_widget'),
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
            padding: const EdgeInsets.fromLTRB(14, 13, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF2F6FED), Color(0xFF6C8CFF)]),
                        boxShadow: [BoxShadow(color: const Color(0xFF2F6FED).withValues(alpha: 0.34), blurRadius: 10, offset: const Offset(0, 4))],
                      ),
                      child: busy
                          ? const Padding(
                              padding: EdgeInsets.all(10),
                              child: CircularProgressIndicator(strokeWidth: 2.1, color: Colors.white),
                            )
                          : Icon(inAction ? Icons.hourglass_top_rounded : Icons.schedule_rounded, color: Colors.white, size: 20),
                    ),
                    const Spacer(),
                    GestureDetector(
                      key: const Key('time_speed_button'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => ref.read(timeSpeedProvider.notifier).state = nextTimeSpeed(speed),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(99)),
                        child: Text(
                          timeSpeedLabel(speed),
                          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: AppColors.primary),
                        ),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Text(
                  time.label,
                  style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: AppColors.text, height: 1.0),
                ),
                const SizedBox(height: 3),
                Text(
                  dateLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.text.withValues(alpha: 0.66)),
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        inAction
                            ? '${time.actionLabel} · ${time.remainingActionLabel}'
                            : 'Zaman otomatik akıyor',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.text.withValues(alpha: 0.52)),
                      ),
                    ),
                    const SizedBox(width: 4),
                    GestureDetector(
                      key: const Key('time_complete_day_button'),
                      behavior: HitTestBehavior.opaque,
                      onTap: busy || inAction
                          ? null
                          : () async {
                              final result = await ref.read(gameSessionProvider.notifier).completeDay();
                              if (!context.mounted) return;
                              showAppSnack(context, result.message, error: !result.ok);
                            },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        decoration: BoxDecoration(
                          color: busy || inAction ? AppColors.surfaceMuted : AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          'Günü Tamamla',
                          style: TextStyle(
                            fontSize: 8.5,
                            fontWeight: FontWeight.w800,
                            color: busy || inAction ? AppColors.textMuted : AppColors.primary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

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
        mainAxisSize: MainAxisSize.min,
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
