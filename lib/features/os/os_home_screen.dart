import 'package:flutter/material.dart';

import '../../application/session/game_session.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/finance/ledger.dart';
import 'os_app_registry.dart';
import 'wallpapers.dart';

/// iOS tarzı ana ekran: duvar kâğıdı, durum çubuğu, üstte "Devam Et", widget'lar,
/// yatay kaydırılan uygulama sayfaları ve sabit dock.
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
  final ScrollController _pageController = ScrollController();
  int _page = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goToPage(int index, double width) {
    if (!_pageController.hasClients) return;
    _pageController.animateTo(index * width, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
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
                if ((d.primaryVelocity ?? 0) > 120) widget.onOpenNotifications();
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
            // Üstte günü bitirme düğmesi.
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Merhaba, Patron', style: AppText.cardTitle.copyWith(fontSize: 18), maxLines: 1, overflow: TextOverflow.ellipsis),
                        Text(
                          '${s.company.name} · ${s.store.name}',
                          style: AppText.small.copyWith(color: AppColors.textSecondary),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  _AdvancePill(busy: session.busy, onTap: session.busy ? null : widget.onAdvance),
                ],
              ),
            ),
            // Widget kartları
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Column(
                children: [
                  _GlassCard(child: _StatsRow(session: session)),
                  const SizedBox(height: 8),
                  if (s.finance.bankrupt || s.lastReport == null)
                    _GlassCard(child: _HintRow(session: session, onOpenApp: widget.onOpenApp))
                  else
                    _GlassCard(child: _LastReportRow(session: session)),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: Row(
                children: [
                  const Expanded(child: Text('Uygulamalar', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.text))),
                  Text('${osHomePages.length} sayfa', style: TextStyle(fontSize: 11, color: AppColors.text.withValues(alpha: 0.6), fontWeight: FontWeight.w600)),
                ],
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  return NotificationListener<ScrollNotification>(
                    onNotification: (n) {
                      final page = (n.metrics.pixels / width).round().clamp(0, osHomePages.length - 1);
                      if (n is ScrollEndNotification) {
                        final target = page * width;
                        if ((n.metrics.pixels - target).abs() > 0.5 && _pageController.hasClients) {
                          _pageController.animateTo(target, duration: const Duration(milliseconds: 220), curve: Curves.easeOutCubic);
                        }
                      }
                      if (page != _page) setState(() => _page = page);
                      return false;
                    },
                    child: SingleChildScrollView(
                      controller: _pageController,
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final apps in osHomePages)
                            SizedBox(
                              width: width,
                              child: GridView.builder(
                                padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: apps.length,
                                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 4,
                                  crossAxisSpacing: 6,
                                  mainAxisSpacing: 8,
                                  mainAxisExtent: 82,
                                ),
                                itemBuilder: (context, index) {
                                  final app = apps[index];
                                  return _OsAppTile(app: app, badge: _badgeFor(app), onTap: () => widget.onOpenApp(app.id));
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            // Sayfa noktaları
            LayoutBuilder(
              builder: (context, constraints) => Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < osHomePages.length; i++)
                    GestureDetector(
                      key: Key('home_page_dot_$i'),
                      onTap: () => _goToPage(i, constraints.maxWidth),
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
                        width: i == _page ? 16 : 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: AppColors.text.withValues(alpha: i == _page ? 0.62 : 0.25),
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            // Dock
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 2, 14, 4),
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

class _AdvancePill extends StatelessWidget {
  const _AdvancePill({required this.busy, required this.onTap});

  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: const Key('advance_day_button'),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(99),
          boxShadow: [BoxShadow(color: AppColors.primary.withValues(alpha: 0.32), blurRadius: 14, offset: const Offset(0, 6))],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (busy)
              const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            else
              const Icon(Icons.play_arrow_rounded, size: 16, color: Colors.white),
            const SizedBox(width: 5),
            const Text('Devam Et', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white)),
          ],
        ),
      ),
    );
  }
}

class _GlassCard extends StatelessWidget {
  const _GlassCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.65)),
        boxShadow: const [BoxShadow(color: Color(0x12506B8F), blurRadius: 14, offset: Offset(0, 6))],
      ),
      child: child,
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.session});
  final GameSession session;

  @override
  Widget build(BuildContext context) {
    final s = session.state;
    final player = s.social.player;
    final cash = LedgerMath.cash(s);
    Widget stat(IconData icon, String label, String value) => Expanded(
          child: Row(
            children: [
              Icon(icon, size: 15, color: AppColors.primary),
              const SizedBox(width: 5),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(value, style: AppText.numberSmall.copyWith(fontSize: 13)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
    return Row(
      children: [
        stat(Icons.account_balance_wallet_outlined, 'Kasa', formatMoney(cash, whole: true)),
        const SizedBox(width: 8),
        stat(Icons.bolt_rounded, 'Enerji', '%${player.energy}'),
        const SizedBox(width: 8),
        stat(Icons.hourglass_bottom_rounded, 'Zaman', '${player.timeSlotsLeft}/4 blok'),
      ],
    );
  }
}

class _HintRow extends StatelessWidget {
  const _HintRow({required this.session, required this.onOpenApp});
  final GameSession session;
  final ValueChanged<String> onOpenApp;

  @override
  Widget build(BuildContext context) {
    final s = session.state;
    final cash = LedgerMath.cash(s);
    late final IconData icon;
    late final String title;
    late final String body;
    String? target;
    final bankrupt = s.finance.bankrupt;

    if (bankrupt) {
      icon = Icons.gpp_bad_outlined;
      title = 'İşletme iflas etti';
      body = 'Bu kayıtta yeni gün ilerletilemez. Ayarlar uygulamasından yeni bir oyun başlatabilirsin.';
      target = 'settings';
    } else if (cash == 0 && s.finance.loans.isEmpty) {
      icon = Icons.account_balance_wallet_outlined;
      title = 'Kuruluş kredisiyle başla';
      body = 'Banka uygulamasından kuruluş kredisi çekerek işine sermaye oluştur.';
      target = 'bank_tarim';
    } else if (s.totalStockUnits == 0 && s.orders.isEmpty) {
      icon = Icons.storefront_outlined;
      title = 'İlk siparişini ver';
      body = 'Pazar uygulamasından rafları doldur; ekmek her sabah fırından gelir.';
      target = 'market';
    } else if (s.orders.isNotEmpty) {
      icon = Icons.local_shipping_outlined;
      title = 'Bekleyen ${s.orders.length} sipariş var';
      body = 'Teslimatları Pazar uygulamasındaki Siparişler bölümünden takip et.';
      target = 'market';
    } else {
      icon = Icons.wb_sunny_outlined;
      title = 'Günü planla';
      body = 'Mesajlarını kontrol et, ardından “Devam Et” ile günü kapat.';
    }

    return InkWell(
      onTap: target == null ? null : () => onOpenApp(target!),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: bankrupt ? AppColors.dangerSoft : AppColors.primarySoft, borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: bankrupt ? AppColors.danger : AppColors.primary, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(body, style: AppText.small.copyWith(height: 1.3), maxLines: 2, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          if (target != null) const Icon(Icons.chevron_right_rounded, size: 19, color: AppColors.textMuted),
        ],
      ),
    );
  }
}

class _LastReportRow extends StatelessWidget {
  const _LastReportRow({required this.session});
  final GameSession session;

  @override
  Widget build(BuildContext context) {
    final s = session.state;
    final last = s.lastReport!;
    Widget kpi(String label, String value, {Color? color}) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(value, style: AppText.numberSmall.copyWith(fontSize: 13, color: color ?? AppColors.text)),
              ),
            ],
          ),
        );
    return Row(
      children: [
        kpi('Ciro', formatMoney(last.revenueKurus, whole: true)),
        kpi('Net kâr', formatSignedMoney(last.netProfitKurus), color: last.netProfitKurus >= 0 ? AppColors.success : AppColors.danger),
        kpi('Memnuniyet', '%${last.avgSatisfaction}'),
        Text(session.clock.shortDateForDayNumber(last.day), style: AppText.small.copyWith(color: AppColors.textMuted)),
      ],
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
          _IconBox(app: app, badge: badge, size: 54, radius: 16),
          const SizedBox(height: 5),
          Text(
            app.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.text, height: 1.1),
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
      child: Center(child: _IconBox(app: app, badge: badge, size: 52, radius: 16, showLabel: false)),
    );
  }
}

class _IconBox extends StatelessWidget {
  const _IconBox({required this.app, required this.badge, required this.size, required this.radius, this.showLabel = true});
  final OsAppDef app;
  final int badge;
  final double size;
  final double radius;
  final bool showLabel;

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
