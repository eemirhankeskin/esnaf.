import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/providers.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/engine/market_math.dart';
import '../shared/pixel_illustration.dart';
import '../shared/soft_widgets.dart';
import 'rename_store_sheet.dart';

class BuildingsScreen extends ConsumerWidget {
  const BuildingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final s = session.state;
    final c = session.content;
    final location = c.location(s.store.locationId);
    final capacity = s.store.capacityUnits;
    final reserved = s.reservedCapacityUnits;
    final monthlyRent = MarketMath.monthlyRent(s, c);
    final cpi = s.economy.cpiIndexMicros / 1000000.0;
    final dailyUtilities = (c.balance.baseDailyUtilitiesKurus * cpi).round();

    return SubPageScaffold(
      title: 'Binalar',
      eyebrow: 'Mağaza ve büyüme alanları',
      trailing: const SoftPill('1 mağaza'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SoftCard(
            padding: EdgeInsets.zero,
            clip: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  height: 176,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFE7F0FF), Color(0xFFD4E3FA)],
                    ),
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        right: -30,
                        top: -36,
                        child: Container(width: 130, height: 130, decoration: const BoxDecoration(color: Color(0x33FFFFFF), shape: BoxShape.circle)),
                      ),
                      Center(
                        child: PixelIllustration(
                          assetName: 'binalar/store_market.png',
                          fallbackIcon: Icons.storefront_rounded,
                          width: 244,
                          height: 154.6,
                          fallbackCircle: false,
                          overlayText: s.store.name,
                          overlayRect: kStoreSignRect,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(s.store.name, style: AppText.cardTitle)),
                          const SoftPill('Kiralık', background: AppColors.surfaceMuted, foreground: AppColors.textSecondary),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text('${location.name}  ·  ${location.description}', style: AppText.small),
                      const SizedBox(height: 10),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: SoftButton(
                          key: const Key('rename_store_button_buildings'),
                          label: 'Dükkân adını değiştir',
                          icon: Icons.edit_outlined,
                          dense: true,
                          variant: SoftButtonVariant.secondary,
                          onPressed: () => showRenameStoreSheet(context, storeId: s.store.id),
                        ),
                      ),
                      const SizedBox(height: 14),
                      ProgressStat(
                        label: 'Depo doluluğu (stok + yoldaki mal)',
                        progress: capacity <= 0 ? 0 : reserved / capacity,
                        valueText: '$reserved / $capacity birim',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SectionHeader(title: 'Konum ve maliyetler'),
          SoftCard(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
            child: Column(
              children: [
                ValueRow(label: 'Konum', value: location.name),
                const SoftRowDivider(vertical: 0),
                ValueRow(label: 'Güncel aylık kira', value: formatMoney(monthlyRent, whole: true)),
                const SoftRowDivider(vertical: 0),
                ValueRow(label: 'Günlük kira tahakkuku', value: formatMoney(MarketMath.dailyRent(s, c, 30), whole: true)),
                const SoftRowDivider(vertical: 0),
                ValueRow(label: 'Günlük elektrik, su, internet', value: formatMoney(dailyUtilities, whole: true)),
                const SoftRowDivider(vertical: 0),
                ValueRow(label: 'Ödeme günü', value: 'Her ayın ${c.balance.payDay}. günü'),
              ],
            ),
          ),
          const SectionHeader(title: 'Büyüme planı'),
          SoftCard(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.lock_clock_rounded, color: AppColors.textSecondary, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Yeni şube, depo, fabrika ve plaza yatırımları sonraki sürümlerde açılacak. Şimdilik kapasiteni ${s.store.capacityUnits} birimle yönetiyorsun.',
                    style: AppText.small.copyWith(height: 1.4),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _roadmap.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              mainAxisExtent: 166,
            ),
            itemBuilder: (context, index) {
              final item = _roadmap[index];
              return _RoadmapTile(
                icon: item.$1,
                title: item.$2,
                note: item.$3,
                assetName: item.$4,
              );
            },
          ),
        ],
      ),
    );
  }
}

const _roadmap = <(IconData, String, String, String?)>[
  (Icons.warehouse_outlined, 'Depo', 'Daha fazla stok alanı', 'binalar/warehouse.png'),
  (Icons.factory_outlined, 'Fabrika', 'Üretim ve tedarik gücü', 'binalar/factory.png'),
  (Icons.store_mall_directory_rounded, 'AVM Mağazası', 'Yüksek trafikli yeni şube', 'binalar/mall_store.png'),
  (Icons.local_shipping_outlined, 'Lojistik', 'Kendi dağıtım ağın', 'araclar/truck.png'),
  (Icons.apartment_rounded, 'Plaza', 'Şirket merkezi ve ofisler', null),
  (Icons.business_center_outlined, 'Ofis', 'Yönetim ve destek ekibi', null),
];

class _RoadmapTile extends StatelessWidget {
  const _RoadmapTile({required this.icon, required this.title, required this.note, this.assetName});

  final IconData icon;
  final String title;
  final String note;
  final String? assetName;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0x99FFFFFF), width: 1.2),
        boxShadow: const [BoxShadow(color: Color(0x0E506B8F), blurRadius: 18, offset: Offset(0, 8))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 82,
            width: double.infinity,
            child: Center(
              child: assetName != null
                  ? PixelIllustration(
                      assetName: assetName!,
                      fallbackIcon: icon,
                      width: 126,
                      height: 80,
                      fallbackCircle: false,
                    )
                  : Container(
                      width: 126,
                      height: 80,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: AppColors.surfaceMuted, borderRadius: BorderRadius.circular(18)),
                      child: Icon(icon, size: 32, color: AppColors.textSecondary),
                    ),
            ),
          ),
          const Spacer(),
          Row(
            children: [
              Expanded(child: Text(title, style: AppText.bodyStrong.copyWith(color: AppColors.textSecondary), maxLines: 1, overflow: TextOverflow.ellipsis)),
              const SoftPill.neutral('Yakında', fontSize: 10.5, padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4)),
            ],
          ),
          const SizedBox(height: 2),
          Text(note, style: AppText.small.copyWith(color: AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}
