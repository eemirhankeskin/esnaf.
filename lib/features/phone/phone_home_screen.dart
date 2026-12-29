import 'package:flutter/material.dart';

import '../../application/session/game_session.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/finance/ledger.dart';
import '../shared/soft_widgets.dart';
import 'app_registry.dart';

/// Telefon ana ekranı: durum çubuğu, günün özeti widget'ı ve uygulama ızgarası.
class PhoneHomeScreen extends StatelessWidget {
  const PhoneHomeScreen({
    super.key,
    required this.session,
    required this.onOpenApp,
    required this.badges,
  });

  final GameSession session;
  final ValueChanged<String> onOpenApp;
  final Map<String, int> badges;

  @override
  Widget build(BuildContext context) {
    final s = session.state;
    final clock = session.clock;
    final upcoming = clock.dateForUpcoming(s.day);
    final player = s.social.player;
    final cash = LedgerMath.cash(s);
    final last = s.lastReport;

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 0, 0, 190),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  clock.dayWithWeekday(upcoming),
                  style: AppText.small.copyWith(color: AppColors.text, fontWeight: FontWeight.w700),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Icon(Icons.signal_cellular_alt_rounded, size: 15, color: AppColors.textSecondary),
              const SizedBox(width: 5),
              const Icon(Icons.wifi_rounded, size: 15, color: AppColors.textSecondary),
              const SizedBox(width: 5),
              const Icon(Icons.battery_full_rounded, size: 17, color: AppColors.textSecondary),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Karşılama ve oyuncu widget'ı
              SoftCard(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        InitialsAvatar(name: s.company.name, size: 46),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Merhaba, Patron', style: AppText.cardTitle),
                              const SizedBox(height: 2),
                              Text(
                                '${s.company.name} · ${s.store.name}',
                                style: AppText.small,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        SoftPill(clock.upcomingShortDate(s.day)),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(child: _HomeStat(label: 'Kasa', value: formatMoney(cash, whole: true), icon: Icons.account_balance_wallet_outlined)),
                        const SizedBox(width: 8),
                        Expanded(child: _HomeStat(label: 'Enerji', value: '%${player.energy}', icon: Icons.bolt_rounded)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _HomeStat(
                            label: 'Zaman',
                            value: '${player.timeSlotsLeft} / 4 blok',
                            icon: Icons.hourglass_bottom_rounded,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Günün özeti / yönlendirme widget'ı (iflas durumunda her zaman uyarı)
              if (s.finance.bankrupt || last == null)
                _HintWidget(session: session, onOpenApp: onOpenApp)
              else
                SoftCard(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Expanded(child: Text('Son gün özeti', style: AppText.cardTitle)),
                          SoftPill.neutral(clock.shortDateForDayNumber(last.day)),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(child: _MiniKpi(label: 'Ciro', value: formatMoney(last.revenueKurus, whole: true))),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _MiniKpi(
                              label: 'Net kâr',
                              value: formatSignedMoney(last.netProfitKurus),
                              color: last.netProfitKurus >= 0 ? AppColors.success : AppColors.danger,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: _MiniKpi(label: 'Memnuniyet', value: '%${last.avgSatisfaction}')),
                        ],
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 18),

              Row(
                children: [
                  const Expanded(child: Text('Uygulamalar', style: AppText.cardTitle)),
                  Text('${phoneApps.length} uygulama', style: AppText.small),
                ],
              ),
              const SizedBox(height: 10),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.zero,
                itemCount: phoneApps.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 12,
                  mainAxisExtent: 92,
                ),
                itemBuilder: (context, index) {
                  final app = phoneApps[index];
                  return _AppTile(
                    app: app,
                    badge: badges[app.id] ?? 0,
                    onTap: () {
                      if (app.comingSoon) {
                        showAppSnack(context, '${app.title} yakında eklenecek.');
                      } else {
                        onOpenApp(app.id);
                      }
                    },
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HomeStat extends StatelessWidget {
  const _HomeStat({required this.label, required this.value, required this.icon});

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(color: AppColors.surfaceMuted, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: AppColors.primary),
              const SizedBox(width: 4),
              Expanded(
                child: Text(label, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: AppColors.textSecondary), maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: AppText.numberSmall.copyWith(fontSize: 14)),
          ),
        ],
      ),
    );
  }
}

class _MiniKpi extends StatelessWidget {
  const _MiniKpi({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(color: AppColors.surfaceMuted, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: AppColors.textSecondary), maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: AppText.numberSmall.copyWith(fontSize: 14, color: color ?? AppColors.text)),
          ),
        ],
      ),
    );
  }
}

class _HintWidget extends StatelessWidget {
  const _HintWidget({required this.session, required this.onOpenApp});

  final GameSession session;
  final ValueChanged<String> onOpenApp;

  @override
  Widget build(BuildContext context) {
    final s = session.state;
    final content = session.content;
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
      target = 'bank';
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
      body = content.npcs.isEmpty ? 'İşlerine göz at, ardından “Devam Et” ile günü kapat.' : 'Mesajlarını kontrol et, ardından “Devam Et” ile günü kapat.';
    }

    return SoftCard(
      onTap: target == null ? null : () => onOpenApp(target!),
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: bankrupt ? AppColors.dangerSoft : AppColors.primarySoft, borderRadius: BorderRadius.circular(14)),
            child: Icon(icon, color: bankrupt ? AppColors.danger : AppColors.primary, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(body, style: AppText.small.copyWith(height: 1.35), maxLines: 2, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          if (target != null) const Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.textMuted),
        ],
      ),
    );
  }
}

class _AppTile extends StatelessWidget {
  const _AppTile({required this.app, required this.badge, required this.onTap});

  final PhoneAppDef app;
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
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: app.background,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: const [BoxShadow(color: Color(0x14506B8F), blurRadius: 12, offset: Offset(0, 6))],
                ),
                child: Icon(app.icon, size: 27, color: app.foreground),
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
                      border: Border.all(color: AppColors.bgTop, width: 1.6),
                    ),
                    child: Text(
                      badge > 9 ? '9+' : '$badge',
                      style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Colors.white, height: 1.0),
                    ),
                  ),
                ),
            ],
          ),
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
