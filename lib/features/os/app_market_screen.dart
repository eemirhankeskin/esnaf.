import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/providers.dart';
import '../../core/money.dart';
import '../../domain/entities/os_layout.dart';
import '../shared/soft_widgets.dart';
import 'os_app_registry.dart';
import 'os_router.dart';

const _marketPurple = Color(0xFF6C4CF5);
const _marketBg = Color(0xFFF5F3FF);

/// AppMarket: sistem dışı uygulamalar ve widget'lar buradan indirilir.
/// Yüklü uygulamalar kaldırılabilir; verileri silinmez.
class AppMarketScreen extends ConsumerStatefulWidget {
  const AppMarketScreen({super.key});

  @override
  ConsumerState<AppMarketScreen> createState() => _AppMarketScreenState();
}

class _AppMarketScreenState extends ConsumerState<AppMarketScreen> {
  int _tab = 0;
  String _category = 'Tümü';

  static const _tabs = ['Keşfet', 'Widgetlar', 'Yüklü'];

  Future<void> _run(Future<dynamic> Function() action) async {
    final result = await action();
    if (!mounted) return;
    final ok = result.ok as bool;
    final message = result.message as String;
    if (message.isNotEmpty) showAppSnack(context, message, error: !ok);
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final layout = session.state.phone.layout;

    return ColoredBox(
      color: _marketBg,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            decoration: const BoxDecoration(
              gradient: LinearGradient(colors: [_marketPurple, Color(0xFF9B6BFF)], begin: Alignment.topLeft, end: Alignment.bottomRight),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.22), borderRadius: BorderRadius.circular(12)),
                      child: const Icon(Icons.storefront_rounded, color: Colors.white, size: 22),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('AppMarket', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Colors.white)),
                          Text('İhtiyacın olan uygulamayı indir, dünyanı kur.', style: TextStyle(fontSize: 10.5, color: Colors.white70)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (var i = 0; i < _tabs.length; i++)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: GestureDetector(
                            key: Key('appmarket_tab_$i'),
                            onTap: () => setState(() => _tab = i),
                            child: Container(
                              height: 34,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: _tab == i ? Colors.white : Colors.white.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: Text(
                                _tabs[i],
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _tab == i ? _marketPurple : Colors.white),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: switch (_tab) {
              1 => _widgetsTab(layout),
              2 => _installedTab(layout),
              _ => _discoverTab(layout),
            },
          ),
        ],
      ),
    );
  }

  Widget _discoverTab(OsLayoutState layout) {
    final all = [
      ...osAllApps.where((a) => !a.system),
      ...osAllApps.where((a) => a.system && !a.dock),
    ];
    final categories = <String>['Tümü', ...{for (final a in all) a.category}];
    final visible = _category == 'Tümü' ? all : all.where((a) => a.category == _category).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 26),
      children: [
        SizedBox(
          height: 34,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: categories.length,
            separatorBuilder: (_, _) => const SizedBox(width: 6),
            itemBuilder: (context, i) {
              final c = categories[i];
              final selected = c == _category;
              return GestureDetector(
                onTap: () => setState(() => _category = c),
                child: Container(
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: selected ? _marketPurple : Colors.white,
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: selected ? _marketPurple : const Color(0xFFE3DDF8)),
                  ),
                  child: Text(c, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: selected ? Colors.white : const Color(0xFF4B3C7A))),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        for (final app in visible) ...[
          _MarketAppCard(
            app: app,
            installed: layout.isInstalled(app.id),
            system: app.system,
            onInstall: () => _run(() => ref.read(gameSessionProvider.notifier).installApp(app.id)),
            onOpen: () {
              if (OsRouter.isReady) {
                OsRouter.openApp(app.id);
              } else {
                Navigator.of(context).pop();
              }
            },
            onRemove: () => _run(() => ref.read(gameSessionProvider.notifier).uninstallApp(app.id)),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _widgetsTab(OsLayoutState layout) {
    final weatherOn = layout.hasWidget('weather');
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 26),
      children: [
        const Text('Ana ekran widget’ları', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF34256B))),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE6E0FA))),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF2F8BE6), Color(0xFF7BC4F5)]),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.wb_sunny_rounded, color: Colors.white, size: 26),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Hava Durumu', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: Color(0xFF1F1A33))),
                    Text('Günlük hava durumu, sıcaklık ve kısa tahmin. İstediğin zaman kaldırabilir, tekrar ekleyebilirsin.', style: TextStyle(fontSize: 10.5, color: Color(0xFF6F678A), height: 1.3)),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              FilledButton(
                key: const Key('appmarket_widget_weather'),
                onPressed: () => _run(() => ref.read(gameSessionProvider.notifier).installWidget('weather')),
                style: FilledButton.styleFrom(
                  backgroundColor: weatherOn ? const Color(0xFFE9E4FA) : _marketPurple,
                  foregroundColor: weatherOn ? const Color(0xFF6C4CF5) : Colors.white,
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                child: Text(weatherOn ? 'Yüklü' : 'Ekle', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: const Color(0xFFEDE9FF), borderRadius: BorderRadius.circular(16)),
          child: const Row(
            children: [
              Icon(Icons.lock_clock_rounded, size: 22, color: _marketPurple),
              SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Zaman widget’ı (tarih + saat)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF34256B))),
                    Text('Oyun motorunun parçasıdır; silinemez/kaldırılamaz, uzun basıp sürükleyerek taşınabilir.', style: TextStyle(fontSize: 10.5, color: Color(0xFF6F678A), height: 1.3)),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (weatherOn) ...[
          const SizedBox(height: 10),
          SoftButton(
            key: const Key('appmarket_remove_weather'),
            label: 'Hava Durumu widget’ını ana ekrandan kaldır',
            variant: SoftButtonVariant.secondary,
            dense: true,
            onPressed: () => _run(() => ref.read(gameSessionProvider.notifier).removeWidget('weather')),
            expand: true,
          ),
        ],
      ],
    );
  }

  Widget _installedTab(OsLayoutState layout) {
    final installed = osAllApps.where((a) => layout.isInstalled(a.id)).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 26),
      children: [
        Text('Yüklü uygulamalar · ${installed.length}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF34256B))),
        const SizedBox(height: 8),
        for (final app in installed) ...[
          _MarketAppCard(
            app: app,
            installed: true,
            system: app.system,
            onInstall: null,
            onOpen: () {
              if (OsRouter.isReady) {
                OsRouter.openApp(app.id);
              } else {
                Navigator.of(context).pop();
              }
            },
            onRemove: app.system ? null : () => _run(() => ref.read(gameSessionProvider.notifier).uninstallApp(app.id)),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _MarketAppCard extends StatelessWidget {
  const _MarketAppCard({
    required this.app,
    required this.installed,
    required this.system,
    required this.onInstall,
    required this.onOpen,
    required this.onRemove,
  });

  final OsAppDef app;
  final bool installed;
  final bool system;
  final VoidCallback? onInstall;
  final VoidCallback? onOpen;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: Key('appmarket_item_${app.id}'),
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFEDE8FC))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: app.background, borderRadius: BorderRadius.circular(14)),
            child: Icon(app.icon, color: app.foreground, size: 25),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(child: Text(app.title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: Color(0xFF211A3A)), maxLines: 1, overflow: TextOverflow.ellipsis)),
                    const SizedBox(width: 5),
                    if (system)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(color: const Color(0xFFEDE9FF), borderRadius: BorderRadius.circular(99)),
                        child: const Text('Sistem', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: _marketPurple)),
                      ),
                  ],
                ),
                const SizedBox(height: 1),
                Text('${app.category} · ${app.priceKurus == 0 ? 'Ücretsiz' : formatMoney(app.priceKurus, whole: true)}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: _marketPurple)),
                const SizedBox(height: 3),
                Text(app.description, style: const TextStyle(fontSize: 10.5, color: Color(0xFF6F678A), height: 1.3)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    if (installed)
                      Expanded(
                        child: FilledButton(
                          key: Key('appmarket_open_${app.id}'),
                          onPressed: onOpen,
                          style: FilledButton.styleFrom(backgroundColor: _marketPurple, foregroundColor: Colors.white, minimumSize: const Size(0, 32), padding: const EdgeInsets.symmetric(horizontal: 10)),
                          child: const Text('Aç', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                        ),
                      )
                    else
                      Expanded(
                        child: FilledButton.icon(
                          key: Key('appmarket_install_${app.id}'),
                          onPressed: onInstall,
                          icon: const Icon(Icons.download_rounded, size: 15),
                          label: const Text('İndir', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                          style: FilledButton.styleFrom(backgroundColor: _marketPurple, foregroundColor: Colors.white, minimumSize: const Size(0, 32), padding: const EdgeInsets.symmetric(horizontal: 10)),
                        ),
                      ),
                    if (installed && !system) ...[
                      const SizedBox(width: 6),
                      Expanded(
                        child: OutlinedButton(
                          key: Key('appmarket_remove_${app.id}'),
                          onPressed: onRemove,
                          style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFD64545), side: const BorderSide(color: Color(0xFFF1C9CB)), minimumSize: const Size(0, 32), padding: const EdgeInsets.symmetric(horizontal: 10)),
                          child: const Text('Kaldır', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                        ),
                      ),
                    ],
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
