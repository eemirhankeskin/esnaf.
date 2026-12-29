import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/providers.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/content/content_models.dart';
import '../chat/chat_thread_screen.dart';
import '../shared/soft_widgets.dart';
import 'lease_sheet.dart';
import 'purchase_sheet.dart';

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
    NpcDef? landlord;
    for (final def in content.npcs) {
      if (def.dialogueKind == 'landlord' && def.linkedId == property.id) {
        landlord = def;
        break;
      }
    }

    final rootContext = Navigator.of(context).context;

    return SoftSheetBody(
      title: property.name,
      subtitle: '${location.name} · ${property.sizeM2} m² · ${property.capacityUnits} birim kapasite',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(property.description, style: AppText.small.copyWith(height: 1.4)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              SoftPill('Aylık ${formatMoney(negotiated ?? property.monthlyRentKurus, whole: true)}'),
              SoftPill.neutral('Depozito ${property.depositMonths} ay'),
              SoftPill.neutral('Yaya trafiği ${location.baseTraffic}'),
              SoftPill.neutral('Mal sahibi: ${property.landlordName}'),
              if (property.isForSale) SoftPill.success('Satılık ${formatMoney(property.salePriceKurus, whole: true)}'),
            ],
          ),
          if (negotiated != null && negotiated < property.monthlyRentKurus) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(color: AppColors.successSoft, borderRadius: BorderRadius.circular(16)),
              child: Text(
                'WhatsApp pazarlığı: aylık kira ${formatMoney(negotiated, whole: true)} '
                '(ilan fiyatı ${formatMoney(property.monthlyRentKurus, whole: true)}). Sözleşmede bu fiyat esas alınır.',
                style: AppText.small.copyWith(color: AppColors.success, fontWeight: FontWeight.w600),
              ),
            ),
          ],
          const SizedBox(height: 12),
          SoftCard(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Column(
              children: [
                if (!isCurrent) ...[
                  ValueRow(label: 'Aylık istenen kira', value: formatMoney(negotiated ?? property.monthlyRentKurus, whole: true), bold: true),
                  ValueRow(label: 'Depozito (${property.depositMonths} ay)', value: formatMoney((negotiated ?? property.monthlyRentKurus) * property.depositMonths, whole: true)),
                ] else if (owned)
                  const ValueRow(label: 'Mülkiyet', value: 'Sizindir — kira yok', valueColor: AppColors.success, bold: true)
                else ...[
                  ValueRow(
                    label: 'Mevcut sözleşme kirası',
                    value: formatMoney(state.contracts.activeLease?.monthlyRentKurus ?? property.monthlyRentKurus, whole: true),
                    bold: true,
                  ),
                  const ValueRow(label: 'Durum', value: 'Kiracı olarak kullanıyorsun'),
                ],
                if (property.isForSale && !owned) ValueRow(label: 'Satın alma fiyatı', value: formatMoney(property.salePriceKurus, whole: true), bold: true),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (landlord != null && !owned) ...[
            SoftButton(
              key: Key('detail_chat_landlord_${property.id}'),
              label: '${property.landlordName} ile Pazarlık Et',
              icon: Icons.chat_bubble_outline_rounded,
              dense: true,
              variant: SoftButtonVariant.secondary,
              onPressed: () {
                Navigator.of(context).pop();
                openChatThread(rootContext, landlord!.id);
              },
              expand: true,
            ),
            const SizedBox(height: 8),
          ],
          if (owned)
            const Text('Bu dükkân şirketine ait; kira gideri işlemez.', style: AppText.small)
          else if (isCurrent) ...[
            if (property.isForSale)
              SoftButton(
                key: Key('detail_buy_${property.id}'),
                label: 'Dükkânı Satın Al · ${formatMoney(property.salePriceKurus, whole: true)}',
                icon: Icons.home_work_outlined,
                dense: true,
                onPressed: () {
                  Navigator.of(context).pop();
                  showPurchaseSheet(rootContext, property.id);
                },
                expand: true,
              )
            else
              const Text('Bu dükkân satılık değil.', style: AppText.small),
          ] else
            SoftButton(
              key: Key('detail_lease_${property.id}'),
              label: 'Kira Sözleşmesi Hazırla',
              icon: Icons.description_outlined,
              dense: true,
              onPressed: () {
                Navigator.of(context).pop();
                showLeaseSheet(rootContext, property.id);
              },
              expand: true,
            ),
          const SizedBox(height: 8),
          SoftButton(
            key: Key('detail_favorite_${property.id}'),
            label: favorite ? 'Favorilerden Çıkar' : 'Favorilere Ekle',
            icon: favorite ? Icons.star_rounded : Icons.star_border_rounded,
            dense: true,
            variant: SoftButtonVariant.secondary,
            onPressed: () => ref.read(gameSessionProvider.notifier).toggleFavoriteProperty(property.id),
            expand: true,
          ),
        ],
      ),
    );
  }
}
