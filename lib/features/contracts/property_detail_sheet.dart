import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/providers.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/content/content_models.dart';
import '../../domain/realestate/property_market.dart';
import '../chat/chat_thread_screen.dart';
import '../os/os_router.dart';
import '../shared/soft_widgets.dart';
import 'lease_sheet.dart';
import 'purchase_sheet.dart';

const _sbYellow = Color(0xFFFFD84D);
const _sbInk = Color(0xFF3A2C00);

Future<void> showPropertyDetailSheet(BuildContext context, String propertyId) {
  return showSoftSheet<void>(context: context, builder: (_) => _PropertyDetailSheet(propertyId: propertyId));
}

class _PropertyDetailSheet extends ConsumerWidget {
  const _PropertyDetailSheet({required this.propertyId});

  final String propertyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final content = session.content;
    final state = session.state;
    final property = content.propertiesById[propertyId];
    if (property == null) return const SizedBox.shrink();
    final location = content.location(property.locationId);
    final store = state.store;
    final isCurrent = store.propertyId == property.id;
    final owned = isCurrent && store.owned;
    final favorite = state.contracts.isFavorite(property.id);
    final negotiated = state.contracts.negotiatedRents[property.id];
    final marketRent = PropertyMarket.currentRent(state, property);
    final marketSalePrice = PropertyMarket.currentSalePrice(state, property);
    final asking = negotiated ?? marketRent;
    final lease = isCurrent ? state.contracts.activeLease : null;
    final imageAsset = location.id == 'loc_avm' ? 'assets/images/binalar/mall_store.png' : 'assets/images/binalar/store_market.png';
    NpcDef? landlord;
    for (final def in content.npcs) {
      if (def.dialogueKind == 'landlord' && def.linkedId == property.id) {
        landlord = def;
        break;
      }
    }

    final rootContext = Navigator.of(context).context;
    final forSale = property.isForSale;

    return SoftSheetBody(
      title: property.name,
      subtitle: '${forSale ? 'Satılık dükkân' : 'Kiralık dükkân'} · ${location.name}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Büyük görsel alanı
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Container(
              height: 150,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: forSale ? const [Color(0xFFDDF3E7), Color(0xFFBFE6D0)] : const [Color(0xFFE4F0FF), Color(0xFFCFE0FA)],
                ),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Image.asset(imageAsset, fit: BoxFit.contain, errorBuilder: (_, _, _) => const Icon(Icons.storefront_rounded, size: 64, color: Color(0xFF7A93B8))),
                  ),
                  Positioned(
                    left: 10,
                    top: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(color: forSale ? const Color(0xFF1F7A4D) : _sbInk, borderRadius: BorderRadius.circular(7)),
                      child: Text(forSale ? 'SATILIK' : 'KİRALIK', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 0.4)),
                    ),
                  ),
                  Positioned(
                    right: 8,
                    top: 8,
                    child: GestureDetector(
                      key: Key('detail_favorite_${property.id}'),
                      onTap: () => ref.read(gameSessionProvider.notifier).toggleFavoriteProperty(property.id),
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                        child: Icon(favorite ? Icons.star_rounded : Icons.star_border_rounded, size: 22, color: favorite ? const Color(0xFFF2A900) : const Color(0xFF8A8A8A)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Aylık kira', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF8A7A50))),
                    Text('[KİRA] ${formatMoney(asking, whole: true)}', style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: Color(0xFF1F1B0C))),
                  ],
                ),
              ),
              const Text('/ ay', style: TextStyle(fontSize: 12, color: Color(0xFF8A7A50), fontWeight: FontWeight.w600)),
            ],
          ),
          if (negotiated != null && negotiated < marketRent) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: const Color(0xFFDDF3E7), borderRadius: BorderRadius.circular(12)),
              child: Text(
                'WhattApp pazarlığı: ${formatMoney(negotiated, whole: true)} (ilan ${formatMoney(marketRent, whole: true)}). Sözleşmede bu fiyat esas alınır.',
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF1F7A4D), height: 1.35),
              ),
            ),
          ],
          const SizedBox(height: 10),
          // Şart satırları: Depozito / Süre / Yıllık artış / Bakım
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(color: const Color(0xFFFFFBF0), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFF0E3B8))),
            child: Column(
              children: [
                _SpecRow(label: 'Depozito', value: owned ? 'Yok (mülk senin)' : '${property.depositMonths} ay · ${formatMoney(asking * property.depositMonths, whole: true)}'),
                _SpecRow(label: 'Süre', value: lease != null && lease.termMonths > 0 ? '${lease.termMonths} ay' : '12 ay (standart)'),
                _SpecRow(label: 'Yıllık artış', value: lease != null && lease.annualIncreaseBps > 0 ? '%${lease.annualIncreaseBps ~/ 100}' : '%20 (standart)'),
                _SpecRow(label: 'Bakım', value: lease != null ? (lease.maintenanceResponsible == 'kiraci' ? 'Kiracıda' : 'Malikte') : 'Kiracıda (standart)'),
                _SpecRow(label: 'Kapasite', value: '${property.sizeM2} m² · ${property.capacityUnits} birim'),
                _SpecRow(label: 'Yaya trafiği', value: '${location.baseTraffic}'),
                _SpecRow(label: 'Mal sahibi', value: property.landlordName, last: true),
              ],
            ),
          ),
          if (forSale) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(color: const Color(0xFFDDF3E7), borderRadius: BorderRadius.circular(12)),
              child: Row(
                children: [
                  const Icon(Icons.sell_outlined, size: 17, color: Color(0xFF1F7A4D)),
                  const SizedBox(width: 7),
                  Expanded(child: Text('Satış fiyatı: ${formatMoney(marketSalePrice, whole: true)}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF1F7A4D)))),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(property.description, style: AppText.small.copyWith(height: 1.4)),
          const SizedBox(height: 12),
          if (landlord != null && !owned) ...[
            Text('${property.landlordName} ile Pazarlık Et', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF7A6A3A))),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: Key('detail_chat_landlord_${property.id}'),
                    onPressed: () {
                      Navigator.of(context).pop();
                      openChatThread(rootContext, landlord!.id);
                    },
                    icon: const Icon(Icons.chat_bubble_outline_rounded, size: 17),
                    label: const Text('Mesaj at', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _sbInk,
                      side: const BorderSide(color: Color(0xFFE0B400)),
                      minimumSize: const Size.fromHeight(44),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    key: Key('detail_offer_${property.id}'),
                    onPressed: () {
                      Navigator.of(context).pop();
                      if (forSale) {
                        showPurchaseSheet(rootContext, property.id);
                      } else {
                        showLeaseSheet(rootContext, property.id);
                      }
                    },
                    icon: const Icon(Icons.local_offer_outlined, size: 17),
                    label: const Text('Teklif ver', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                    style: FilledButton.styleFrom(
                      backgroundColor: _sbYellow,
                      foregroundColor: _sbInk,
                      minimumSize: const Size.fromHeight(44),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          if (owned)
            const Text('Bu dükkân şirketine ait; kira gideri işlemez.', style: AppText.small)
          else if (isCurrent)
            if (forSale)
              SoftButton(
                key: Key('detail_buy_${property.id}'),
                label: 'Dükkânı Satın Al · ${formatMoney(marketSalePrice, whole: true)}',
                icon: Icons.home_work_outlined,
                dense: true,
                onPressed: () {
                  Navigator.of(context).pop();
                  showPurchaseSheet(rootContext, property.id);
                },
                expand: true,
              )
            else
              const Text('Bu dükkân satılık değil.', style: AppText.small)
          else
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SoftButton(
                key: Key('detail_lease_${property.id}'),
                label: 'Kira Sözleşmesi Hazırla',
                icon: Icons.description_outlined,
                dense: true,
                variant: SoftButtonVariant.secondary,
                onPressed: () {
                  Navigator.of(context).pop();
                  showLeaseSheet(rootContext, property.id);
                },
                expand: true,
              ),
            ),
          if (forSale && !isCurrent && !owned) ...[
            SoftButton(
              key: Key('detail_buy_${property.id}'),
              label: 'Satın Al · ${formatMoney(marketSalePrice, whole: true)}',
              icon: Icons.home_work_outlined,
              dense: true,
              onPressed: () {
                Navigator.of(context).pop();
                showPurchaseSheet(rootContext, property.id);
              },
              expand: true,
            ),
            const SizedBox(height: 8),
          ],
          SoftButton(
            key: Key('detail_favorite_${property.id}'),
            label: favorite ? 'Favorilerden Çıkar' : 'Favorilere Ekle',
            icon: favorite ? Icons.star_rounded : Icons.star_border_rounded,
            dense: true,
            variant: SoftButtonVariant.secondary,
            onPressed: () => ref.read(gameSessionProvider.notifier).toggleFavoriteProperty(property.id),
            expand: true,
          ),
          const SizedBox(height: 8),
          SoftButton(
            key: Key('detail_map_${property.id}'),
            label: 'Haritada Gör · ${location.name}',
            icon: Icons.map_rounded,
            dense: true,
            variant: SoftButtonVariant.secondary,
            onPressed: () {
              Navigator.of(context).pop();
              OsRouter.openMap(MapOpenTarget(
                id: 'property_${property.id}',
                name: property.name,
                lat: location.lat,
                lon: location.lon,
              ));
            },
            expand: true,
          ),
        ],
      ),
    );
  }
}

class _SpecRow extends StatelessWidget {
  const _SpecRow({required this.label, required this.value, this.last = false});
  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(border: last ? null : const Border(bottom: BorderSide(color: Color(0xFFF3EAD0)))),
      child: Row(
        children: [
          SizedBox(width: 98, child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF8A7A50)))),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF2B2410)), maxLines: 1, overflow: TextOverflow.ellipsis)),
        ],
      ),
    );
  }
}
