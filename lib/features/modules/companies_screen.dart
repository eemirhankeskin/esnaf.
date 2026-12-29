import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/providers.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/content/content_models.dart';
import '../../domain/engine/market_math.dart';
import '../../domain/finance/ledger.dart';
import '../shared/pixel_illustration.dart';
import '../shared/soft_widgets.dart';
import 'rename_store_sheet.dart';

class CompaniesScreen extends ConsumerWidget {
  const CompaniesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final s = session.state;
    final c = session.content;
    final clock = session.clock;
    final location = c.location(s.store.locationId);
    final rent = MarketMath.monthlyRent(s, c);
    final capacity = s.store.capacityUnits;

    return SubPageScaffold(
      title: 'Şirketlerim',
      eyebrow: 'Tek şirket · Tek mağaza',
      trailing: SoftPill(clock.upcomingShortDate(s.day)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SoftCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    InitialsAvatar(name: s.company.name, size: 52),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.company.name, style: AppText.cardTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                          const SizedBox(height: 3),
                          Text('Şahıs işletmesi  ·  Kuruluş: ${clock.longDate(clock.dateForDayNumber(1))}', style: AppText.small, maxLines: 1, overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                const Text('Tahmini şirket değeri', style: AppText.label),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(formatMoney(LedgerMath.companyValue(s, c), whole: true), style: AppText.numberHero),
                ),
                const SizedBox(height: 8),
                const Text('Net varlıklar + son 30 günün kâr beklentisi. Muhasebe değeri net varlıklardır.', style: AppText.small),
              ],
            ),
          ),
          const SectionHeader(title: 'Şirket nabzı'),
          SoftCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                ProgressStat(label: 'Marka itibarı', progress: s.company.reputation / 100, valueText: '${s.company.reputation} / 100'),
                const SizedBox(height: 14),
                ProgressStat(label: 'Müşteri memnuniyeti', progress: s.customers.averageSatisfaction / 100),
                const SizedBox(height: 14),
                ProgressStat(label: 'Müşteri sadakati', progress: s.customers.averageLoyalty / 100),
              ],
            ),
          ),
          const SectionHeader(title: 'Mağaza'),
          SoftCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const PixelIllustration(
                      assetName: 'binalar/store_market.png',
                      fallbackIcon: Icons.storefront_rounded,
                      width: 82,
                      height: 52,
                      fallbackCircle: false,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.store.name, style: AppText.cardTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                          const SizedBox(height: 2),
                          Text(location.name, style: AppText.small),
                        ],
                      ),
                    ),
                    const SoftPill('Kiralık', background: AppColors.surfaceMuted, foreground: AppColors.textSecondary),
                  ],
                ),
                const SizedBox(height: 10),
                Text(location.description, style: AppText.meta),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: SoftButton(
                    key: const Key('rename_store_button'),
                    label: 'Dükkân adını değiştir',
                    icon: Icons.edit_outlined,
                    dense: true,
                    variant: SoftButtonVariant.secondary,
                    onPressed: () => showRenameStoreSheet(context, storeId: s.store.id),
                  ),
                ),
                const SizedBox(height: 14),
                ProgressStat(
                  label: 'Depo kapasitesi (stok + yoldaki mal)',
                  progress: capacity <= 0 ? 0 : s.reservedCapacityUnits / capacity,
                  valueText: '${s.reservedCapacityUnits} / $capacity',
                ),
                const SoftRowDivider(),
                ValueRow(label: 'Güncel aylık kira', value: formatMoney(rent, whole: true)),
                ValueRow(label: 'Açık tedarik siparişi', value: '${s.orders.length} kalem'),
                ValueRow(label: 'Çalışan sayısı', value: '${s.employees.length} kişi'),
              ],
            ),
          ),
          const SectionHeader(title: 'Müşteri segmentleri'),
          for (final seg in c.segments) ...[
            _SegmentCard(segment: seg, metric: s.customers.segments[seg.id]),
            const SizedBox(height: 10),
          ],
          const SoftCard(
            padding: EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, color: AppColors.textSecondary, size: 19),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Yeni şube, holding ve şirket satın alma özellikleri sonraki sürümlerde eklenecek. Şimdilik tek şirket ve tek mağazayla büyüyorsun.',
                    style: AppText.small,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentCard extends StatelessWidget {
  const _SegmentCard({required this.segment, required this.metric});

  final SegmentDef segment;
  final dynamic metric;

  @override
  Widget build(BuildContext context) {
    final satisfaction = metric?.satisfaction as int? ?? 0;
    final loyalty = metric?.loyalty as int? ?? 0;
    return SoftCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(segment.name, style: AppText.bodyStrong)),
              SoftPill('%${(segment.shareBps / 100).round()} ziyaretçi'),
            ],
          ),
          const SizedBox(height: 4),
          Text(segment.description, style: AppText.small),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: ProgressStat(label: 'Memnuniyet', progress: satisfaction / 100)),
              const SizedBox(width: 14),
              Expanded(child: ProgressStat(label: 'Sadakat', progress: loyalty / 100)),
            ],
          ),
        ],
      ),
    );
  }
}
