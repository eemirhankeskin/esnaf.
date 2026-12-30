import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../core/money.dart';
import '../../domain/content/content_models.dart';
import '../../domain/entities/game_state.dart';
import '../../domain/entities/vehicles.dart';
import '../../domain/vehicles/vehicle_math.dart';
import '../shared/soft_widgets.dart';
import 'os_router.dart';

const _garageBg = Color(0xFF10151F);
const _garageCard = Color(0xFF1B2330);
const _garageAccent = Color(0xFFFF8A3D);
const _garageMuted = Color(0xFF98A6B8);

/// Garaj uygulaması: kişisel araçlar, sıfır/ikinci el pazarı, galeri işletmesi
/// ve sanayi ustasıyla iletişim. Koyu lacivert + turuncu otomotiv arayüzü.
class GarageAppScreen extends ConsumerStatefulWidget {
  const GarageAppScreen({super.key, required this.session});
  final GameSession session;

  @override
  ConsumerState<GarageAppScreen> createState() => _GarageAppScreenState();
}

class _GarageAppScreenState extends ConsumerState<GarageAppScreen> {
  int _tab = 0;
  final ScrollController _scroll = ScrollController();
  static const _tabs = ['Araçlarım', 'Sıfır', 'İkinci El', 'Galeri'];

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _selectTab(int index) {
    setState(() => _tab = index);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(0);
    });
  }

  Future<void> _run(Future<dynamic> Function() action, {bool errorAsDialog = false}) async {
    final result = await action();
    if (!mounted) return;
    final ok = result.ok as bool;
    final message = result.message as String;
    if (ok) {
      showAppSnack(context, message);
    } else if (errorAsDialog) {
      await showMessageDialog(context, title: 'İşlem yapılamadı', body: message);
    } else {
      showAppSnack(context, message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull ?? widget.session;
    return ColoredBox(
      color: _garageBg,
      child: Column(
        children: [
          Container(
            color: _garageCard,
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            child: Row(
              children: [
                for (var i = 0; i < _tabs.length; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: GestureDetector(
                        key: Key('garage_tab_$i'),
                        onTap: () => _selectTab(i),
                        child: Container(
                          height: 34,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _tab == i ? _garageAccent : Colors.white.withValues(alpha: 0.06),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              _tabs[i],
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: _tab == i ? const Color(0xFF17130E) : Colors.white70),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              controller: _scroll,
              key: ValueKey('garage_list_$_tab'),
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 28),
              children: switch (_tab) {
                1 => _newTab(session),
                2 => _usedTab(session),
                3 => _galleryTab(session),
                _ => _myCarsTab(session),
              },
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _myCarsTab(GameSession session) {
    final state = session.state;
    final content = session.content;
    final personal = state.vehicles.personal;
    final children = <Widget>[
      _DarkHeaderCard(
        title: 'Kişisel garajın',
        value: '${personal.length} araç',
        subtitle: 'Araçlarını satabilir, bakım için ustaya yazabilirsin.',
        icon: Icons.garage_rounded,
      ),
      const SizedBox(height: 10),
      if (personal.isEmpty)
        const _DarkEmpty(
          icon: Icons.directions_car_outlined,
          title: 'Garajın boş',
          body: 'Sıfır veya İkinci El sekmesinden ilk aracını alabilirsin.',
        )
      else
        for (final vehicle in personal) ...[
          _OwnedVehicleCard(
            vehicle: vehicle,
            def: content.carsById[vehicle.carId],
            valueKurus: VehicleCommandsValue.resale(vehicle, content, state),
            onSell: () async {
              final ok = await showConfirmDialog(
                context,
                title: '${vehicle.name} satılsın mı?',
                body: 'Araç ${formatMoney(VehicleCommandsValue.resale(vehicle, content, state), whole: true)} fiyatla satılacak ve garajından çıkacak.',
                confirmLabel: 'Sat',
              );
              if (!ok || !mounted) return;
              await _run(() => ref.read(gameSessionProvider.notifier).sellVehicle(vehicle.id));
            },
            onMechanic: () {
              if (OsRouter.isReady) {
                OsRouter.openChat('npc_usta_mehmet');
              } else {
                showAppSnack(context, 'Usta Mehmet’e WhattApp’ten yazabilirsin.');
              }
            },
          ),
          const SizedBox(height: 10),
        ],
    ];
    return children;
  }

  List<Widget> _newTab(GameSession session) {
    final state = session.state;
    final content = session.content;
    return [
      _DarkHeaderCard(
        title: 'Sıfır araç pazarı',
        value: '${content.cars.cars.length} model',
        subtitle: 'Peşin fiyatla satın al; araç plakalı olarak garajına eklenir.',
        icon: Icons.directions_car_filled_rounded,
      ),
      const SizedBox(height: 10),
      for (final def in content.cars.cars) ...[
        _CatalogCard(
          def: def,
          priceKurus: VehicleMath.newCarPrice(def, state),
          buttonKey: Key('buy_car_${def.id}'),
          buttonLabel: 'Satın Al',
          subtitle: '${def.brand} · ${def.year} · ${def.fuel} · ${def.seats} kişilik',
          onBuy: () async {
            final price = VehicleMath.newCarPrice(def, state);
            final ok = await showConfirmDialog(
              context,
              title: '${def.name} alınsın mı?',
              body: 'Peşin fiyat ${formatMoney(price, whole: true)}. Tutar likit nakitten düşülür.',
              confirmLabel: 'Satın Al',
            );
            if (!ok || !mounted) return;
            await _run(() => ref.read(gameSessionProvider.notifier).buyNewCar(def.id), errorAsDialog: true);
          },
        ),
        const SizedBox(height: 8),
      ],
    ];
  }

  List<Widget> _usedTab(GameSession session) {
    final state = session.state;
    final content = session.content;
    return [
      const _DarkHeaderCard(
        title: 'İkinci el pazarı',
        value: 'Günlük ilanlar',
        subtitle: 'Normal vatandaşların satışa çıkardığı araçlar her gün yenilenir.',
        icon: Icons.handshake_rounded,
      ),
      const SizedBox(height: 10),
      for (final def in content.cars.cars) ...[
        Builder(builder: (context) {
          final listing = VehicleMath.usedListingFor(content: content, state: state, def: def);
          final sold = state.vehicles.soldUsedKeys.contains(listing.key);
          return _CatalogCard(
            def: def,
            priceKurus: listing.priceKurus,
            buttonKey: Key('buy_used_car_${def.id}'),
            buttonLabel: sold ? 'Bugün satıldı' : 'Satın Al',
            subtitle: '${listing.year} · %${listing.condition} kondisyon · ${listing.mileageKm} km · ${listing.sellerName}',
            onBuy: sold
                ? null
                : () async {
                    final ok = await showConfirmDialog(
                      context,
                      title: '${def.name} alınsın mı?',
                      body: 'İkinci el fiyat ${formatMoney(listing.priceKurus, whole: true)} · '
                          'Kondisyon %${listing.condition} · ${listing.mileageKm} km.',
                      confirmLabel: 'Satın Al',
                    );
                    if (!ok || !mounted) return;
                    await _run(() => ref.read(gameSessionProvider.notifier).buyUsedCar(def.id), errorAsDialog: true);
                  },
          );
        }),
        const SizedBox(height: 8),
      ],
    ];
  }

  List<Widget> _galleryTab(GameSession session) {
    final state = session.state;
    final content = session.content;
    if (!state.vehicles.galleryOpen) {
      final fee = content.cars.galleryLicenseFeeKurus;
      return [
        _DarkHeaderCard(
          title: 'Oto galeri kur',
          value: formatMoney(fee, whole: true),
          subtitle: 'Ruhsat ve kurulum giderini öde, galeri stoğuna toptan araç alıp kârla sat.',
          icon: Icons.storefront_rounded,
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: _garageCard, borderRadius: BorderRadius.circular(16)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Galeri açıldığında sıfır araçları toptan fiyatla stoğa alabilir, satışa çıkarabilirsin. '
                'Müşteriler her gün galerine uğrar; araç satıldığında kâr/zarar deftere işlenir.',
                style: TextStyle(fontSize: 12, height: 1.4, color: _garageMuted),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const Key('gallery_open_button'),
                onPressed: () async {
                  final ok = await showConfirmDialog(
                    context,
                    title: 'Galeri kurulsun mu?',
                    body: 'Kurulum gideri ${formatMoney(fee, whole: true)}.',
                    confirmLabel: 'Galeriyi Kur',
                  );
                  if (!ok || !mounted) return;
                  await _run(() => ref.read(gameSessionProvider.notifier).openGallery(), errorAsDialog: true);
                },
                icon: const Icon(Icons.store_rounded, size: 18),
                label: Text('Galeriyi Kur · ${formatMoney(fee, whole: true)}', style: const TextStyle(fontWeight: FontWeight.w800)),
                style: FilledButton.styleFrom(backgroundColor: _garageAccent, foregroundColor: const Color(0xFF17130E)),
              ),
            ],
          ),
        ),
      ];
    }
    final stock = state.vehicles.gallery;
    return [
      _DarkHeaderCard(
        title: 'Galeri stoğum',
        value: '${stock.length} araç',
        subtitle: 'Satışa çıkarılan araçlar günlük olarak müşteri bulur.',
        icon: Icons.storefront_rounded,
      ),
      const SizedBox(height: 10),
      if (stock.isEmpty)
        const _DarkEmpty(
          icon: Icons.car_rental_outlined,
          title: 'Galeri stoğu boş',
          body: 'Aşağıdaki toptan katalogdan araç alıp stoğa ekleyebilirsin.',
        )
      else
        for (final vehicle in stock) ...[
          Builder(builder: (context) {
            final def = content.carsById[vehicle.carId];
            final salePrice = def == null ? vehicle.listedPriceKurus : VehicleMath.gallerySalePrice(vehicle, def, state);
            return Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: _garageCard, borderRadius: BorderRadius.circular(16)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(_iconFor(def?.iconKey ?? 'sedan'), color: _garageAccent, size: 26),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(vehicle.name, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: Colors.white)),
                            Text(
                              '${vehicle.plate} · %${vehicle.condition} · ${vehicle.mileageKm} km · ${VehicleMath.conditionLabel(vehicle)}',
                              style: const TextStyle(fontSize: 10.5, color: _garageMuted),
                            ),
                          ],
                        ),
                      ),
                      Text(formatMoney(salePrice, whole: true), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF7CE3A4))),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (vehicle.listedForSale)
                    Row(
                      children: [
                        Expanded(child: Text('Satışta · ${formatMoney(vehicle.listedPriceKurus, whole: true)}', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: _garageAccent))),
                        TextButton(
                          key: Key('gallery_unlist_${vehicle.id}'),
                          onPressed: () => _run(() => ref.read(gameSessionProvider.notifier).unlistGalleryVehicle(vehicle.id)),
                          child: const Text('İlandan Kaldır', style: TextStyle(color: _garageMuted, fontSize: 11.5)),
                        ),
                      ],
                    )
                  else
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton(
                        key: Key('gallery_list_${vehicle.id}'),
                        onPressed: vehicle.isBroken
                            ? null
                            : () => _run(() => ref.read(gameSessionProvider.notifier).listGalleryVehicle(vehicle.id)),
                        style: FilledButton.styleFrom(backgroundColor: _garageAccent, foregroundColor: const Color(0xFF17130E), minimumSize: const Size(0, 34)),
                        child: Text(vehicle.isBroken ? 'Önce tamir et' : 'Satışa Çıkar', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                      ),
                    ),
                ],
              ),
            );
          }),
          const SizedBox(height: 8),
        ],
      const SizedBox(height: 10),
      const Text('Galeri için toptan araç al', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Colors.white)),
      const SizedBox(height: 8),
      for (final def in content.cars.cars) ...[
        _CatalogCard(
          def: def,
          priceKurus: VehicleMath.wholesalePrice(def, state, content.cars),
          buttonKey: Key('gallery_buy_${def.id}'),
          buttonLabel: 'Stoğa Al',
          subtitle: 'Toptan fiyat · ${def.brand} · ${def.year}',
          onBuy: () async {
            final price = VehicleMath.wholesalePrice(def, state, content.cars);
            final ok = await showConfirmDialog(
              context,
              title: '${def.name} galeri stoğuna alınsın mı?',
              body: 'Toptan fiyat ${formatMoney(price, whole: true)}. Araç galeri stoğuna eklenir.',
              confirmLabel: 'Stoğa Al',
            );
            if (!ok || !mounted) return;
            await _run(() => ref.read(gameSessionProvider.notifier).buyNewCar(def.id, forGallery: true), errorAsDialog: true);
          },
        ),
        const SizedBox(height: 8),
      ],
    ];
  }
}

/// UI'nin ihtiyaç duyduğu değerleme kısayolu (domain komutlarına bağımlılığı azaltır).
abstract final class VehicleCommandsValue {
  static int resale(Vehicle vehicle, GameContent content, GameState state) {
    final def = content.carsById[vehicle.carId];
    if (def == null) return vehicle.purchasePriceKurus;
    return VehicleMath.marketValue(vehicle, def, state);
  }
}

class _DarkHeaderCard extends StatelessWidget {
  const _DarkHeaderCard({required this.title, required this.value, required this.subtitle, required this.icon});
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF243247), Color(0xFF171F2C)]),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _garageAccent.withValues(alpha: 0.28)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: _garageAccent.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(13)),
            child: Icon(icon, color: _garageAccent, size: 23),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: _garageMuted)),
                Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Colors.white, height: 1.15)),
                const SizedBox(height: 2),
                Text(subtitle, style: const TextStyle(fontSize: 10.5, color: _garageMuted, height: 1.3)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DarkEmpty extends StatelessWidget {
  const _DarkEmpty({required this.icon, required this.title, required this.body});
  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 18),
      decoration: BoxDecoration(color: _garageCard, borderRadius: BorderRadius.circular(16)),
      child: Column(
        children: [
          Icon(icon, size: 36, color: _garageAccent),
          const SizedBox(height: 8),
          Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: Colors.white)),
          const SizedBox(height: 4),
          Text(body, style: const TextStyle(fontSize: 11.5, color: _garageMuted, height: 1.35), textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

class _OwnedVehicleCard extends StatelessWidget {
  const _OwnedVehicleCard({
    required this.vehicle,
    required this.def,
    required this.valueKurus,
    required this.onSell,
    required this.onMechanic,
  });
  final Vehicle vehicle;
  final CarDef? def;
  final int valueKurus;
  final VoidCallback onSell;
  final VoidCallback onMechanic;

  @override
  Widget build(BuildContext context) {
    final broken = vehicle.isBroken;
    final statusColor = broken ? const Color(0xFFF26B6B) : (vehicle.condition < 60 ? const Color(0xFFF2B84B) : const Color(0xFF7CE3A4));
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: _garageCard, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(color: _garageAccent.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
                child: Icon(_iconFor(def?.iconKey ?? 'sedan'), color: _garageAccent, size: 24),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(vehicle.name, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text('${vehicle.plate} · ${def?.fuel ?? ''} · ${vehicle.mileageKm} km', style: const TextStyle(fontSize: 10.5, color: _garageMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: statusColor.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(99)),
                child: Text(VehicleMath.conditionLabel(vehicle), style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: statusColor)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Kondisyon', style: TextStyle(fontSize: 10, color: _garageMuted)),
                    const SizedBox(height: 3),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: (vehicle.condition / 100).clamp(0.0, 1.0),
                        minHeight: 6,
                        backgroundColor: const Color(0xFF2B3647),
                        valueColor: AlwaysStoppedAnimation<Color>(statusColor),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Text('Piyasa değeri', style: TextStyle(fontSize: 10, color: _garageMuted)),
                  Text(formatMoney(valueKurus, whole: true), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Colors.white)),
                ],
              ),
            ],
          ),
          if (broken) ...[
            const SizedBox(height: 8),
            const Text('Araç arızalı: Usta Mehmet’e yazıp tamir ettirmeden satış değeri düşük kalır.', style: TextStyle(fontSize: 10.5, color: Color(0xFFF26B6B), height: 1.3)),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: Key('garage_mechanic_${vehicle.id}'),
                  onPressed: onMechanic,
                  icon: const Icon(Icons.build_rounded, size: 15),
                  label: const Text('Ustaya Yaz', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                  style: OutlinedButton.styleFrom(foregroundColor: _garageAccent, side: BorderSide(color: _garageAccent.withValues(alpha: 0.5)), minimumSize: const Size(0, 36)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  key: Key('sell_vehicle_${vehicle.id}'),
                  onPressed: onSell,
                  icon: const Icon(Icons.sell_rounded, size: 15),
                  label: const Text('Sat', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                  style: FilledButton.styleFrom(backgroundColor: _garageAccent, foregroundColor: const Color(0xFF17130E), minimumSize: const Size(0, 36)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CatalogCard extends StatelessWidget {
  const _CatalogCard({
    required this.def,
    required this.priceKurus,
    required this.buttonKey,
    required this.buttonLabel,
    required this.subtitle,
    required this.onBuy,
  });
  final CarDef def;
  final int priceKurus;
  final Key buttonKey;
  final String buttonLabel;
  final String subtitle;
  final VoidCallback? onBuy;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
      decoration: BoxDecoration(color: _garageCard, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: _garageAccent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
            child: Icon(_iconFor(def.iconKey), color: _garageAccent, size: 23),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(def.name, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 1),
                Text(subtitle, style: const TextStyle(fontSize: 10, color: _garageMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(formatMoney(priceKurus, whole: true), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF7CE3A4))),
              ],
            ),
          ),
          const SizedBox(width: 6),
          FilledButton(
            key: buttonKey,
            onPressed: onBuy,
            style: FilledButton.styleFrom(
              backgroundColor: _garageAccent,
              foregroundColor: const Color(0xFF17130E),
              disabledBackgroundColor: const Color(0xFF2B3647),
              disabledForegroundColor: _garageMuted,
              minimumSize: const Size(0, 34),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text(buttonLabel, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }
}

IconData _iconFor(String iconKey) {
  switch (iconKey) {
    case 'ekonomi':
      return Icons.directions_car_filled_rounded;
    case 'suv':
      return Icons.airport_shuttle_rounded;
    case 'ticari':
      return Icons.local_shipping_rounded;
    case 'elektrik':
      return Icons.electric_car_rounded;
    case 'klasik':
      return Icons.time_to_leave_rounded;
    case 'spor':
      return Icons.sports_motorsports_rounded;
    default:
      return Icons.directions_car_rounded;
  }
}
