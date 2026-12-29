import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/providers.dart';
import '../../core/game_clock.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/content/content_models.dart';
import '../../domain/entities/contracts.dart';
import '../../domain/entities/operations.dart';
import '../../domain/realestate/contract_math.dart';
import '../shared/soft_widgets.dart';
import 'lease_sheet.dart';
import 'property_detail_sheet.dart';
import 'purchase_sheet.dart';

/// Sahibinden uygulaması: aktif kira/satın alma sözleşmeleri, maddeleri, geçmiş ve
/// filtre/favori destekli dükkân ilanları. İlan detayında mülk sahibiyle pazarlık bağlantısı vardır.
class ContractsScreen extends ConsumerStatefulWidget {
  const ContractsScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  ConsumerState<ContractsScreen> createState() => _ContractsScreenState();
}

class _ContractsScreenState extends ConsumerState<ContractsScreen> {
  String _filter = 'all';

  Future<void> _toggleFavorite(String propertyId) async {
    final result = await ref.read(gameSessionProvider.notifier).toggleFavoriteProperty(propertyId);
    if (!mounted) return;
    showAppSnack(context, result.message, error: !result.ok);
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final s = session.state;
    final c = session.content;
    final clock = session.clock;
    final lease = s.contracts.activeLease;
    final history = s.contracts.contracts.where((x) => x != lease).toList().reversed.toList();
    final favorites = s.contracts.favorites;
    final listings = c.properties.where((p) {
      switch (_filter) {
        case 'rent':
          return p.monthlyRentKurus > 0;
        case 'sale':
          return p.isForSale;
        case 'favorites':
          return s.contracts.isFavorite(p.id);
        default:
          return true;
      }
    }).toList();

    return SubPageScaffold(
      embedded: widget.embedded,
      title: 'Sahibinden',
      eyebrow: s.store.owned ? 'Dükkân sahibi · İlanlar ve sözleşmeler' : 'Dükkân ilanları · Kira ve satın alma',
      trailing: SoftPill('${favorites.length} favori'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (s.store.owned)
            SoftCard(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(color: AppColors.successSoft, borderRadius: BorderRadius.circular(15)),
                    child: const Icon(Icons.home_work_outlined, color: AppColors.success, size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Dükkânın sahibisin', style: AppText.cardTitle),
                        const SizedBox(height: 3),
                        Text(
                          '${s.store.name} · ${c.location(s.store.locationId).name}. Kira ödemiyorsun; bakım ve tadilat sana ait.',
                          style: AppText.small,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            )
          else if (lease != null)
            _LeaseCard(lease: lease, cpiIndexMicros: s.economy.cpiIndexMicros, clock: clock)
          else
            const SoftCard(
              child: SoftEmptyState(
                icon: Icons.description_outlined,
                title: 'Aktif kira sözleşmesi yok',
                body: 'Aşağıdaki ilanlardan bir dükkân seçerek kira sözleşmesi hazırlayabilirsin.',
              ),
            ),
          if (history.isNotEmpty) ...[
            const SectionHeader(title: 'Sözleşme geçmişi'),
            SoftCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Column(
                children: [
                  for (var i = 0; i < history.length; i++) ...[
                    if (i > 0) const SoftRowDivider(vertical: 0),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(history[i].title, style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                                const SizedBox(height: 2),
                                Text(
                                  '${history[i].propertyName} · ${history[i].landlordName} · ${clock.shortDateForDayNumber(history[i].startDay)}',
                                  style: AppText.small,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          SoftPill.neutral(_statusLabel(history[i].status)),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SectionHeader(title: 'İlanlar'),
          SegmentedPills(
            labels: const ['Tümü', 'Kiralık', 'Satılık', 'Favoriler'],
            selectedIndex: const ['all', 'rent', 'sale', 'favorites'].indexOf(_filter),
            onChanged: (i) => setState(() => _filter = const ['all', 'rent', 'sale', 'favorites'][i]),
          ),
          const SizedBox(height: 12),
          if (listings.isEmpty)
            const SoftCard(
              child: SoftEmptyState(
                icon: Icons.search_off_rounded,
                title: 'Bu filtrede ilan yok',
                body: 'Başka bir filtre seçebilir veya ilanları favorilere ekleyebilirsin.',
              ),
            )
          else
            for (final property in listings) ...[
              _PropertyCard(
                key: ValueKey('property_card_${property.id}'),
                property: property,
                location: c.location(property.locationId),
                store: s.store,
                favorite: s.contracts.isFavorite(property.id),
                negotiatedRent: s.contracts.negotiatedRents[property.id],
                onFavorite: () => _toggleFavorite(property.id),
                onTap: () => showPropertyDetailSheet(context, property.id),
              ),
              const SizedBox(height: 10),
            ],
          const SizedBox(height: 4),
          const Text(
            'İlan kartına dokunarak detayları görebilir, favorilere ekleyebilir ve mülk sahibiyle WhatsApp’tan kira pazarlığı yapabilirsin. '
            'Kira sözleşmesinde süre, yıllık artış, depozito, erken fesih tazminatı ve bakım sorumluluğu pazarlık konusudur; '
            'kira 3 gün gecikirse ihtar, 7 gün gecikirse hukuki tazminat ve depozito kaybı doğar.',
            style: AppText.small,
          ),
        ],
      ),
    );
  }

  static String _statusLabel(String status) {
    switch (status) {
      case 'terminated':
        return 'Feshedildi';
      case 'completed':
        return 'Tamamlandı';
      case 'expired':
        return 'Süresi doldu';
      case 'breached':
        return 'İhlal';
      default:
        return 'Yürürlükte';
    }
  }
}

class _LeaseCard extends StatelessWidget {
  const _LeaseCard({required this.lease, required this.cpiIndexMicros, required this.clock});

  final Contract lease;
  final int cpiIndexMicros;
  final GameClock clock;

  @override
  Widget build(BuildContext context) {
    final currentRent = ContractMath.effectiveMonthlyRent(lease.monthlyRentKurus, cpiIndexMicros);
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(14)),
                child: const Icon(Icons.description_outlined, color: AppColors.primary, size: 21),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(lease.propertyName, style: AppText.cardTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 2),
                    Text('${lease.landlordName} · ${lease.title}', style: AppText.small, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              lease.breachDays > 0 ? SoftPill.danger('${lease.breachDays} gün gecikme') : const SoftPill('Aktif'),
            ],
          ),
          if (lease.breachDays > 0) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(color: AppColors.dangerSoft, borderRadius: BorderRadius.circular(14)),
              child: Text(
                'Kira ${lease.breachDays} gündür ödenmedi. 7. günde hukuki tazminat doğar ve depozito iade edilmez.',
                style: AppText.small.copyWith(color: AppColors.danger, fontWeight: FontWeight.w600),
              ),
            ),
          ],
          const SizedBox(height: 12),
          ValueRow(label: 'Güncel aylık kira', value: formatMoney(currentRent, whole: true), bold: true),
          ValueRow(label: 'Sözleşme kirası', value: formatMoney(lease.monthlyRentKurus, whole: true)),
          ValueRow(label: 'Depozito', value: lease.depositKurus > 0 ? formatMoney(lease.depositKurus, whole: true) : 'Yok'),
          ValueRow(
            label: 'Dönem',
            value: lease.termMonths == 0
                ? 'Süresiz'
                : '${lease.termMonths} ay · ${lease.endDay > 0 ? clock.shortDateForDayNumber(lease.endDay) : ''} bitiş',
          ),
          ValueRow(label: 'Yıllık kira artışı', value: lease.annualIncreaseBps == 0 ? 'Yok' : '%${lease.annualIncreaseBps ~/ 100}'),
          ValueRow(
            label: 'Erken fesih',
            value: lease.earlyTerminationPenaltyMonths == 0 ? 'Tazminat yok' : '${lease.earlyTerminationPenaltyMonths} aylık kira',
          ),
          ValueRow(label: 'Bakım ve tadilat', value: ContractMath.maintenanceLabel(lease.maintenanceResponsible)),
          if (lease.clauses.isNotEmpty) ...[
            const SoftRowDivider(),
            const Text('Sözleşme maddeleri', style: AppText.label),
            const SizedBox(height: 6),
            for (final clause in lease.clauses)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  '• ${clause.title}: ${clause.description}',
                  style: AppText.small.copyWith(height: 1.35),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _PropertyCard extends StatelessWidget {
  const _PropertyCard({
    super.key,
    required this.property,
    required this.location,
    required this.store,
    required this.favorite,
    required this.negotiatedRent,
    required this.onFavorite,
    required this.onTap,
  });

  final PropertyDef property;
  final LocationDef location;
  final Store store;
  final bool favorite;
  final int? negotiatedRent;
  final VoidCallback onFavorite;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isCurrent = property.id == store.propertyId;
    final owned = isCurrent && store.owned;
    final rent = negotiatedRent ?? property.monthlyRentKurus;
    return SoftCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(child: Text(property.name, style: AppText.cardTitle, maxLines: 2, overflow: TextOverflow.ellipsis)),
                        if (owned) ...[
                          const SizedBox(width: 6),
                          const SoftPill.success('Sizin'),
                        ] else if (isCurrent) ...[
                          const SizedBox(width: 6),
                          const SoftPill('Mevcut'),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text('${location.name} · ${property.sizeM2} m² · ${property.capacityUnits} birim kapasite', style: AppText.small),
                  ],
                ),
              ),
              IconButton(
                key: Key('favorite_property_${property.id}'),
                tooltip: favorite ? 'Favorilerden çıkar' : 'Favorilere ekle',
                onPressed: onFavorite,
                icon: Icon(favorite ? Icons.star_rounded : Icons.star_border_rounded, color: favorite ? AppColors.warning : AppColors.textMuted, size: 24),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(property.description, style: AppText.small.copyWith(height: 1.35)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              SoftPill('Aylık ${formatMoney(rent, whole: true)}'),
              if (negotiatedRent != null && negotiatedRent! < property.monthlyRentKurus)
                const SoftPill.success('Pazarlık yapıldı', icon: Icons.handshake_outlined),
              SoftPill.neutral('Depozito ${property.depositMonths} ay'),
              SoftPill.neutral('Yaya trafiği ${location.baseTraffic}'),
              if (property.isForSale) SoftPill.success('Satılık ${formatMoney(property.salePriceKurus, whole: true)}'),
            ],
          ),
          const SizedBox(height: 12),
          if (owned)
            const Text('Bu dükkân şirketine ait; kira gideri işlemez.', style: AppText.small)
          else if (isCurrent) ...[
            if (property.isForSale)
              SoftButton(
                key: Key('buy_property_${property.id}'),
                label: 'Dükkânı Satın Al · ${formatMoney(property.salePriceKurus, whole: true)}',
                icon: Icons.home_work_outlined,
                dense: true,
                variant: SoftButtonVariant.secondary,
                onPressed: () => showPurchaseSheet(context, property.id),
                expand: true,
              )
            else
              const Text('Bu dükkân satılık değil.', style: AppText.small),
          ] else
            SoftButton(
              key: Key('lease_property_${property.id}'),
              label: 'Kira Sözleşmesi Hazırla',
              icon: Icons.description_outlined,
              dense: true,
              variant: SoftButtonVariant.secondary,
              onPressed: () => showLeaseSheet(context, property.id),
              expand: true,
            ),
        ],
      ),
    );
  }
}
