import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../core/game_clock.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/content/content_models.dart';
import '../../domain/entities/contracts.dart';
import '../../domain/entities/operations.dart';
import '../../domain/realestate/contract_math.dart';
import '../../domain/realestate/property_market.dart';
import '../chat/chat_screen.dart' show avatarPalette;
import '../chat/chat_thread_screen.dart';
import '../shared/soft_widgets.dart';
import 'lease_sheet.dart';
import 'property_detail_sheet.dart';

const sbYellow = Color(0xFFFFD84D);
const sbYellowSoft = Color(0xFFFFF3C4);
const sbInk = Color(0xFF3A2C00);

/// Sahibinden uygulaması: sarı başlık, arama ve filtre çipleri, ilan kartları,
/// Favoriler / İlan ver / Mesajlar sekmeleri ve ilan detayına geçiş.
class ContractsScreen extends ConsumerStatefulWidget {
  const ContractsScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  ConsumerState<ContractsScreen> createState() => _ContractsScreenState();
}

class _ContractsScreenState extends ConsumerState<ContractsScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  int _tab = 0; // 0 ilanlar, 1 favoriler, 2 ilan ver, 3 mesajlar
  String _filter = 'all'; // all | rent | sale
  String _sort = 'default'; // default | rent_asc | rent_desc
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _toggleFavorite(String propertyId) async {
    final result = await ref.read(gameSessionProvider.notifier).toggleFavoriteProperty(propertyId);
    if (!mounted) return;
    showAppSnack(context, result.message, error: !result.ok);
  }

  Future<void> _openFilters() async {
    await showSoftSheet<void>(
      context: context,
      builder: (sheetContext) => SoftSheetBody(
        title: 'Filtrele',
        subtitle: 'İlanları sıralama ölçütünü seç.',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final opt in const [
              ('default', 'Önerilen sıralama', Icons.recommend_outlined),
              ('rent_asc', 'Kira: düşükten yükseğe', Icons.arrow_upward_rounded),
              ('rent_desc', 'Kira: yüksekten düşüğe', Icons.arrow_downward_rounded),
            ]) ...[
              InkWell(
                key: Key('sahibinden_sort_${opt.$1}'),
                borderRadius: BorderRadius.circular(14),
                onTap: () {
                  setState(() => _sort = opt.$1);
                  Navigator.of(sheetContext).pop();
                },
                child: Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: _sort == opt.$1 ? sbYellowSoft : Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _sort == opt.$1 ? const Color(0xFFE0B400) : AppColors.divider),
                  ),
                  child: Row(
                    children: [
                      Icon(opt.$3, size: 19, color: sbInk),
                      const SizedBox(width: 10),
                      Expanded(child: Text(opt.$2, style: AppText.bodyStrong)),
                      if (_sort == opt.$1) const Icon(Icons.check_circle_rounded, size: 19, color: Color(0xFFB08600)),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<PropertyDef> _visibleListings(GameSession session) {
    final s = session.state;
    final q = _query.trim().toLowerCase();
    var list = session.content.properties.where((p) {
      if (_tab == 1) {
        if (!s.contracts.isFavorite(p.id)) return false;
      } else {
        if (_filter == 'rent' && p.monthlyRentKurus <= 0) return false;
        if (_filter == 'sale' && !p.isForSale) return false;
      }
      if (q.isEmpty) return true;
      final location = session.content.location(p.locationId).name;
      return p.name.toLowerCase().contains(q) || p.description.toLowerCase().contains(q) || p.landlordName.toLowerCase().contains(q) || location.toLowerCase().contains(q);
    }).toList();
    int rentOf(PropertyDef p) => PropertyMarket.currentRent(s, p);
    if (_sort == 'rent_asc') {
      list.sort((a, b) => rentOf(a).compareTo(rentOf(b)));
    } else if (_sort == 'rent_desc') {
      list.sort((a, b) => rentOf(b).compareTo(rentOf(a)));
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final s = session.state;
    final favorites = s.contracts.favorites;
    final landlordNpcs = session.content.npcs.where((n) => n.dialogueKind == 'landlord').toList();
    final unread = landlordNpcs.fold<int>(0, (a, n) => a + s.social.unreadFor(n.id));

    return ColoredBox(
      color: const Color(0xFFFFF9E8),
      child: Column(
        children: [
          // Arama + filtre çipleri
          Container(
            color: sbYellow,
            padding: const EdgeInsets.fromLTRB(12, 2, 12, 10),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(99)),
                        child: Row(
                          children: [
                            const Icon(Icons.search_rounded, size: 20, color: Color(0xFF8A7A3A)),
                            const SizedBox(width: 6),
                            Expanded(
                              child: TextField(
                                key: const Key('sahibinden_search_field'),
                                controller: _searchCtrl,
                                onChanged: (v) => setState(() => _query = v),
                                style: const TextStyle(fontSize: 13.5, color: sbInk),
                                decoration: const InputDecoration(
                                  hintText: 'Dükkân, araç, eşya ara',
                                  hintStyle: TextStyle(fontSize: 13.5, color: Color(0xFF9C8E55)),
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  isDense: true,
                                  contentPadding: EdgeInsets.zero,
                                ),
                              ),
                            ),
                            if (_query.isNotEmpty)
                              GestureDetector(
                                onTap: () {
                                  _searchCtrl.clear();
                                  setState(() => _query = '');
                                },
                                child: const Icon(Icons.close_rounded, size: 18, color: Color(0xFF8A7A3A)),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      key: const Key('sahibinden_filter_button'),
                      onTap: _openFilters,
                      child: Container(
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(99)),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.tune_rounded, size: 17, color: sbInk),
                            SizedBox(width: 5),
                            Text('Filtrele', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: sbInk)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _FilterChip(label: 'Tümü', selected: _tab == 0 && _filter == 'all', onTap: () => setState(() { _tab = 0; _filter = 'all'; })),
                            _FilterChip(label: 'Kiralık', selected: _tab == 0 && _filter == 'rent', onTap: () => setState(() { _tab = 0; _filter = 'rent'; })),
                            _FilterChip(label: 'Satılık', selected: _tab == 0 && _filter == 'sale', onTap: () => setState(() { _tab = 0; _filter = 'sale'; })),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text('${favorites.length} favori', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: sbInk)),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: switch (_tab) {
              1 => _listingsTab(session),
              2 => _postTab(session),
              3 => _messagesTab(session, landlordNpcs),
              _ => _listingsTab(session),
            },
          ),
          _BottomBar(tab: _tab, favoriteCount: favorites.length, unread: unread, onChanged: (i) => setState(() => _tab = i)),
        ],
      ),
    );
  }

  Widget _listingsTab(GameSession session) {
    final s = session.state;
    final c = session.content;
    final clock = session.clock;
    final lease = s.contracts.activeLease;
    final listings = _visibleListings(session);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
        if (_tab == 0) ...[
          if (s.store.owned)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFFFE38A))),
              child: Row(
                children: [
                  const Icon(Icons.home_work_outlined, color: Color(0xFFB08600), size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Dükkânın sahibisin', style: AppText.bodyStrong),
                        const SizedBox(height: 2),
                        Text('${s.store.name} · ${c.location(s.store.locationId).name}. Kira ödemiyorsun; bakım ve tadilat sana ait.', style: AppText.small),
                      ],
                    ),
                  ),
                ],
              ),
            )
          else if (lease != null)
            _LeaseSummaryCard(lease: lease, cpiIndexMicros: s.economy.cpiIndexMicros, clock: clock),
        ],
        if (listings.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
            child: Column(
              children: [
                const Icon(Icons.search_off_rounded, size: 38, color: Color(0xFFB8A45C)),
                const SizedBox(height: 10),
                Text(_tab == 1 ? 'Henüz favori ilanın yok' : 'Bu aramada ilan bulunamadı', style: AppText.cardTitle, textAlign: TextAlign.center),
                const SizedBox(height: 5),
                Text(
                  _tab == 1 ? 'Beğendiğin ilanlardaki yıldıza dokunarak buraya ekleyebilirsin.' : 'Arama kelimesini veya filtreyi değiştirip tekrar dene.',
                  style: AppText.meta,
                  textAlign: TextAlign.center,
                ),
              ],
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
              marketRent: PropertyMarket.currentRent(s, property),
              marketSalePrice: PropertyMarket.currentSalePrice(s, property),
              priceUpdated: PropertyMarket.rentUpdated(s, property),
              onFavorite: () => _toggleFavorite(property.id),
              onTap: () => showPropertyDetailSheet(context, property.id),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }

  Widget _postTab(GameSession session) => _PostListingTab(session: session);

  Widget _messagesTab(GameSession session, List<NpcDef> landlords) {
    final s = session.state;
    if (landlords.isEmpty) {
      return const Center(child: Padding(padding: EdgeInsets.all(28), child: Text('Mülk sahibi kişi bulunamadı.', style: AppText.meta, textAlign: TextAlign.center)));
    }
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 22),
      itemCount: landlords.length,
      separatorBuilder: (_, _) => const Divider(height: 1, indent: 72, color: Color(0xFFF1E6C4)),
      itemBuilder: (context, index) {
        final npc = landlords[index];
        final palette = avatarPalette(npc.id);
        final last = s.social.messages.where((m) => m.npcId == npc.id).toList();
        final lastMsg = last.isEmpty ? null : last.last;
        final unread = s.social.unreadFor(npc.id);
        final property = session.content.properties.where((p) => p.id == npc.linkedId).toList();
        final propertyName = property.isEmpty ? '' : property.first.name;
        return Material(
          color: Colors.white,
          child: InkWell(
            key: Key('sahibinden_chat_${npc.id}'),
            onTap: () => openChatThread(context, npc.id),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(
                children: [
                  InitialsAvatar(name: npc.name, size: 44, background: palette.$1, foreground: palette.$2),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text(npc.name, style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis)),
                            if (unread > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                decoration: BoxDecoration(color: const Color(0xFF2E9E4F), borderRadius: BorderRadius.circular(99)),
                                child: Text('$unread', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white)),
                              ),
                          ],
                        ),
                        Text(propertyName.isEmpty ? npc.role : '$propertyName · ${npc.role}', style: AppText.small, maxLines: 1, overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 2),
                        Text(lastMsg?.text ?? 'Henüz mesaj yok. WhattApp’tan yazabilirsin.', style: AppText.small.copyWith(color: AppColors.textSecondary), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.chat_bubble_outline_rounded, size: 18, color: Color(0xFF128C4A)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? sbInk : Colors.white.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(99),
          ),
          child: Text(
            label,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: selected ? sbYellow : sbInk),
          ),
        ),
      ),
    );
  }
}

class _LeaseSummaryCard extends StatelessWidget {
  const _LeaseSummaryCard({required this.lease, required this.cpiIndexMicros, required this.clock});

  final Contract lease;
  final int cpiIndexMicros;
  final GameClock clock;

  @override
  Widget build(BuildContext context) {
    final currentRent = ContractMath.effectiveMonthlyRent(lease.monthlyRentKurus, cpiIndexMicros);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFFFE38A))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: sbYellowSoft, borderRadius: BorderRadius.circular(11)),
                child: const Icon(Icons.description_outlined, size: 19, color: Color(0xFF9A7400)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(lease.propertyName, style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text(
                      '${lease.landlordName} · ${lease.title}',
                      style: AppText.small,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              lease.breachDays > 0 ? SoftPill.danger('${lease.breachDays} gün gecikme') : SoftPill('Aktif'),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: _MiniLeaseCell(label: 'Güncel kira', value: '${formatMoney(currentRent, whole: true)} / ay')),
              Expanded(child: _MiniLeaseCell(label: 'Depozito', value: lease.depositKurus > 0 ? formatMoney(lease.depositKurus, whole: true) : 'Yok')),
              Expanded(
                child: _MiniLeaseCell(
                  label: 'Dönem',
                  value: lease.termMonths == 0 ? 'Süresiz' : '${lease.termMonths} ay',
                ),
              ),
            ],
          ),
          if (lease.breachDays > 0) ...[
            const SizedBox(height: 8),
            Text(
              'Kira ${lease.breachDays} gündür ödenmedi. 7. günde hukuki tazminat doğar ve depozito iade edilmez.',
              style: AppText.small.copyWith(color: AppColors.danger, fontWeight: FontWeight.w600),
            ),
          ],
        ],
      ),
    );
  }
}

class _MiniLeaseCell extends StatelessWidget {
  const _MiniLeaseCell({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Color(0xFF8E7F55))),
        const SizedBox(height: 1),
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: sbInk))),
      ],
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
    required this.marketRent,
    required this.marketSalePrice,
    required this.priceUpdated,
    required this.onFavorite,
    required this.onTap,
  });

  final PropertyDef property;
  final LocationDef location;
  final Store store;
  final bool favorite;
  final int? negotiatedRent;
  final int marketRent;
  final int marketSalePrice;
  final bool priceUpdated;
  final VoidCallback onFavorite;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isCurrent = property.id == store.propertyId;
    final owned = isCurrent && store.owned;
    final rent = negotiatedRent ?? marketRent;
    final forSale = property.isForSale;
    final imageAsset = location.id == 'loc_avm' ? 'assets/images/binalar/mall_store.png' : 'assets/images/binalar/store_market.png';

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [BoxShadow(color: Color(0x1A8A6D00), blurRadius: 12, offset: Offset(0, 5))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.white,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Görsel kutusu
              SizedBox(
                height: 126,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: forSale ? const [Color(0xFFDDF3E7), Color(0xFFBFE6D0)] : const [Color(0xFFE4F0FF), Color(0xFFCFE0FA)],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 10, bottom: 6),
                      child: Image.asset(imageAsset, fit: BoxFit.contain, errorBuilder: (_, _, _) => const Icon(Icons.storefront_rounded, size: 54, color: Color(0xFF7A93B8))),
                    ),
                    Positioned(
                      left: 10,
                      top: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: forSale ? const Color(0xFF1F7A4D) : sbInk,
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Text(
                          forSale ? 'SATILIK' : 'KİRALIK',
                          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 0.4),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 8,
                      top: 8,
                      child: GestureDetector(
                        key: Key('favorite_property_${property.id}'),
                        onTap: onFavorite,
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 6, offset: Offset(0, 2))]),
                          child: Icon(favorite ? Icons.star_rounded : Icons.star_border_rounded, size: 21, color: favorite ? const Color(0xFFF2A900) : const Color(0xFF8A8A8A)),
                        ),
                      ),
                    ),
                    if (owned || isCurrent)
                      Positioned(
                        right: 10,
                        bottom: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(99)),
                          child: Text(
                            owned ? 'Sizin' : 'Mevcut',
                            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: sbInk),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              // Bilgiler
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(property.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF1F1B0C)), maxLines: 2, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 2),
                    Text(
                      '${forSale ? 'Satılık dükkân' : 'Kiralık dükkân'} · ${location.name} · ${property.sizeM2} m²',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF7A6A3A)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '[KİRA] ${formatMoney(rent, whole: true)}',
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF1F1B0C)),
                              ),
                              const SizedBox(height: 1),
                              const Text('/ ay', style: TextStyle(fontSize: 11, color: Color(0xFF8A7A50))),
                            ],
                          ),
                        ),
                        if (forSale)
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text('[SATILIK] ${formatMoney(marketSalePrice, whole: true)}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF1F7A4D))),
                              const Text('peşin', style: TextStyle(fontSize: 10.5, color: Color(0xFF8A9A8E))),
                            ],
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _TinyTag('Depozito ${property.depositMonths} ay'),
                        _TinyTag('Kapasite ${property.capacityUnits}'),
                        if (priceUpdated && negotiatedRent == null) const _TinyTag('Güncel fiyat', highlight: true),
                        if (negotiatedRent != null && negotiatedRent! < marketRent)
                          const _TinyTag('Pazarlık yapıldı', highlight: true),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            property.description,
                            style: const TextStyle(fontSize: 11.5, height: 1.35, color: Color(0xFF6B6349)),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Icon(Icons.chevron_right_rounded, size: 20, color: Color(0xFFB8A45C)),
                      ],
                    ),
                    if (!owned && !isCurrent) ...[
                      const SizedBox(height: 9),
                      SizedBox(
                        height: 36,
                        child: OutlinedButton.icon(
                          key: Key('lease_property_${property.id}'),
                          onPressed: () => showLeaseSheet(context, property.id),
                          icon: const Icon(Icons.description_outlined, size: 16),
                          label: const Text('Kira Sözleşmesi Hazırla', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: sbInk,
                            side: const BorderSide(color: Color(0xFFE0B400)),
                            backgroundColor: sbYellowSoft.withValues(alpha: 0.5),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                            padding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TinyTag extends StatelessWidget {
  const _TinyTag(this.label, {this.highlight = false});
  final String label;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: highlight ? const Color(0xFFDDF3E7) : const Color(0xFFF6F1DD),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: highlight ? const Color(0xFF1F7A4D) : const Color(0xFF6E5C28)),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.tab, required this.favoriteCount, required this.unread, required this.onChanged});

  final int tab;
  final int favoriteCount;
  final int unread;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final items = [
      ('İlanlar', Icons.list_alt_rounded, 0),
      ('Favoriler', Icons.star_rounded, favoriteCount),
      ('İlan ver', Icons.add_box_rounded, 0),
      ('Mesajlar', Icons.chat_bubble_rounded, unread),
    ];
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFF0E3B8))),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            for (var i = 0; i < items.length; i++)
              Expanded(
                child: GestureDetector(
                  key: Key('sahibinden_tab_$i'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Icon(items[i].$2, size: 23, color: tab == i ? sbInk : const Color(0xFFA79B72)),
                            if (items[i].$3 > 0)
                              Positioned(
                                right: -10,
                                top: -5,
                                child: Container(
                                  constraints: const BoxConstraints(minWidth: 16),
                                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                  decoration: BoxDecoration(color: i == 1 ? const Color(0xFFF2A900) : const Color(0xFFE5484D), borderRadius: BorderRadius.circular(99)),
                                  child: Text(
                                    '${items[i].$3}',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Colors.white),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          items[i].$1,
                          style: TextStyle(fontSize: 10.5, fontWeight: tab == i ? FontWeight.w800 : FontWeight.w600, color: tab == i ? sbInk : const Color(0xFFA79B72)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PostListingTab extends ConsumerStatefulWidget {
  const _PostListingTab({required this.session});
  final GameSession session;

  @override
  ConsumerState<_PostListingTab> createState() => _PostListingTabState();
}

class _PostListingTabState extends ConsumerState<_PostListingTab> {
  final TextEditingController _priceCtrl = TextEditingController();
  String _kind = 'kira';
  String? _error;
  bool _busy = false;
  bool _initialized = false;

  @override
  void dispose() {
    _priceCtrl.dispose();
    super.dispose();
  }

  int _defaultPrice(GameSession session) {
    final state = session.state;
    final property = session.content.propertiesById[state.store.propertyId];
    if (property == null) return 0;
    if (_kind == 'satis' && property.isForSale) return PropertyMarket.currentSalePrice(state, property);
    final rent = PropertyMarket.currentRent(state, property);
    return rent > 0 ? rent : (property.monthlyRentKurus > 0 ? property.monthlyRentKurus : 1000000);
  }

  Future<void> _publish() async {
    if (_busy) return;
    final price = parseTlToKurus(_priceCtrl.text);
    if (price == null) {
      setState(() => _error = 'Geçerli bir fiyat gir (ör. 19500).');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref.read(gameSessionProvider.notifier).createOwnListing(kind: _kind, priceKurus: price);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!result.ok) _error = result.message;
    });
    if (result.ok) showAppSnack(context, result.message);
  }

  Future<void> _remove(OwnListing listing) async {
    final result = await ref.read(gameSessionProvider.notifier).removeOwnListing(listing.id);
    if (!mounted) return;
    showAppSnack(context, result.message, error: !result.ok);
  }

  Future<void> _accept(OwnListing listing, ListingOffer offer) async {
    final result = await ref.read(gameSessionProvider.notifier).acceptListingOffer(listingId: listing.id, offerId: offer.id);
    if (!mounted) return;
    showAppSnack(context, result.message, error: !result.ok);
  }

  Future<void> _reject(OwnListing listing, ListingOffer offer) async {
    final result = await ref.read(gameSessionProvider.notifier).rejectListingOffer(listingId: listing.id, offerId: offer.id);
    if (!mounted) return;
    showAppSnack(context, result.message, error: !result.ok);
  }

  Future<void> _counter(OwnListing listing, ListingOffer offer) async {
    final message = await showSoftSheet<String>(
      context: context,
      builder: (_) => _OfferCounterSheet(listing: listing, offer: offer),
    );
    if (!mounted || message == null) return;
    showAppSnack(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull ?? widget.session;
    final state = session.state;
    final store = state.store;
    final storeProperty = session.content.propertiesById[store.propertyId];
    final active = state.contracts.activeOwnListings;
    final agreed = state.contracts.agreedOwnListings;
    if (!_initialized) {
      _initialized = true;
      _priceCtrl.text = editableTl(_defaultPrice(session));
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFFFE38A))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(color: sbYellowSoft, borderRadius: BorderRadius.circular(14)),
                    child: const Icon(Icons.add_business_rounded, size: 24, color: Color(0xFF9A7400)),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('İlan Ver', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF1F1B0C))),
                        Text('Dükkânın için kira veya satış ilanı oluştur.', style: TextStyle(fontSize: 11.5, color: Color(0xFF7A6A3A))),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                decoration: BoxDecoration(color: sbYellowSoft.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(11)),
                child: Row(
                  children: [
                    const Icon(Icons.storefront_rounded, size: 16, color: sbInk),
                    const SizedBox(width: 7),
                    Expanded(child: Text('Dükkânın: ${store.name}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: sbInk), maxLines: 1, overflow: TextOverflow.ellipsis)),
                  ],
                ),
              ),
              if (!store.owned) ...[
                const SizedBox(height: 10),
                Container(
                  key: const Key('own_listing_need_owner'),
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                  decoration: BoxDecoration(color: const Color(0xFFFFF1DC), borderRadius: BorderRadius.circular(11)),
                  child: const Row(
                    children: [
                      Icon(Icons.lock_outline_rounded, size: 16, color: Color(0xFF9A7400)),
                      SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          'İlan verebilmek için dükkânın sahibi olmalısın. Sahibi.com’da dükkânını satın aldıktan sonra ilanını yayınlayabilirsin.',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF7A5A16)),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: _KindChip(label: 'Kiralık', selected: _kind == 'kira', key: const Key('own_listing_kind_kira'), onTap: () => setState(() {
                    _kind = 'kira';
                    _priceCtrl.text = editableTl(_defaultPrice(session));
                  }))),
                  const SizedBox(width: 8),
                  Expanded(child: _KindChip(label: 'Satılık', selected: _kind == 'satis', key: const Key('own_listing_kind_satis'), onTap: () => setState(() {
                    _kind = 'satis';
                    _priceCtrl.text = editableTl(_defaultPrice(session));
                  }))),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('own_listing_price_field'),
                controller: _priceCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: _kind == 'kira' ? 'Aylık kira (₺)' : 'Satış fiyatı (₺)',
                  hintText: 'Ör. 19500',
                  prefixIcon: const Icon(Icons.sell_outlined, size: 18),
                ),
              ),
              if (storeProperty != null) ...[
                const SizedBox(height: 6),
                Text(
                  'Piyasa referansı: ${formatMoney(_kind == 'kira' ? PropertyMarket.currentRent(state, storeProperty) : PropertyMarket.currentSalePrice(state, storeProperty), whole: true)} · ${session.content.location(storeProperty.locationId).name}',
                  style: const TextStyle(fontSize: 10.5, color: Color(0xFF8A7A50)),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFFB4453C))),
              ],
              const SizedBox(height: 12),
              SizedBox(
                height: 44,
                child: FilledButton.icon(
                  key: const Key('own_listing_publish'),
                  onPressed: _busy || !store.owned ? null : _publish,
                  icon: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.campaign_rounded, size: 18),
                  label: const Text('İlanı Yayınla', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                  style: FilledButton.styleFrom(backgroundColor: sbInk, foregroundColor: sbYellow, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 6),
          child: Text('Yayındaki İlanlarım · ${active.length}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF6E5C28))),
        ),
        if (active.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(16)),
            child: const Text('Henüz yayında ilanın yok. Yukarıdaki formla dükkânın için ilan oluşturabilirsin.', style: TextStyle(fontSize: 12, color: Color(0xFF8A7A50)), textAlign: TextAlign.center),
          )
        else
          for (final listing in active.reversed) ...[
            Container(
              key: Key('own_listing_${listing.id}'),
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.fromLTRB(13, 11, 10, 11),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15), border: Border.all(color: const Color(0xFFFFE38A))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(color: sbYellowSoft, borderRadius: BorderRadius.circular(11)),
                        child: Icon(listing.kind == 'kira' ? Icons.vpn_key_rounded : Icons.home_work_rounded, size: 18, color: sbInk),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${store.name} · ${listing.kind == 'kira' ? 'Kiralık' : 'Satılık'}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF1F1B0C)), maxLines: 1, overflow: TextOverflow.ellipsis),
                            Text('${formatMoney(listing.priceKurus, whole: true)}${listing.kind == 'kira' ? ' / ay' : ''} · ${session.clock.shortDateForDayNumber(listing.day == 0 ? 1 : listing.day)}', style: const TextStyle(fontSize: 11, color: Color(0xFF7A6A3A))),
                          ],
                        ),
                      ),
                      TextButton(
                        key: Key('own_listing_remove_${listing.id}'),
                        onPressed: () => _remove(listing),
                        style: TextButton.styleFrom(foregroundColor: const Color(0xFFB4453C), padding: const EdgeInsets.symmetric(horizontal: 8), minimumSize: const Size(0, 32)),
                        child: const Text('Kaldır', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                      ),
                    ],
                  ),
                  if (listing.offers.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    const Divider(height: 1, color: Color(0xFFF1E6C4)),
                    Padding(
                      padding: const EdgeInsets.only(top: 7, bottom: 2),
                      child: Text(
                        'Teklifler · ${listing.pendingOffers.length} bekleyen / ${listing.offers.length} toplam',
                        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF8A7A50)),
                      ),
                    ),
                    for (final offer in listing.offers.reversed)
                      _OfferRow(
                        offer: offer,
                        onAccept: () => _accept(listing, offer),
                        onReject: () => _reject(listing, offer),
                        onCounter: () => _counter(listing, offer),
                      ),
                  ],
                ],
              ),
            ),
          ],
        if (agreed.isNotEmpty) ...[
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(left: 2, bottom: 6),
            child: Text('Anlaşmalar · ${agreed.length}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF6E5C28))),
          ),
          for (final listing in agreed.reversed)
            Container(
              key: Key('own_listing_deal_${listing.id}'),
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
              decoration: BoxDecoration(color: const Color(0xFFF1FAF3), borderRadius: BorderRadius.circular(15), border: Border.all(color: const Color(0xFFBFE6D0))),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(color: const Color(0xFFDDF3E7), borderRadius: BorderRadius.circular(11)),
                    child: Icon(listing.kind == 'kira' ? Icons.handshake_rounded : Icons.sell_rounded, size: 18, color: const Color(0xFF1F7A4D)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${store.name} · ${listing.kind == 'kira' ? 'Kiralık' : 'Satılık'} · ${listing.acceptedOffer!.npcName}',
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF1F1B0C)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          _dealSubtitle(session, listing),
                          style: const TextStyle(fontSize: 11, color: Color(0xFF4F6B57)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }

  String _dealSubtitle(GameSession session, OwnListing listing) {
    final offer = listing.acceptedOffer!;
    final amount = formatMoney(offer.amountKurus, whole: true);
    if (listing.kind != 'kira') return '$amount · Satış tamamlandı';
    if (offer.status == 'terminated') return '$amount / ay · Anlaşma sonlandı';
    final next = offer.nextPaymentDay > 0
        ? ' · Sonraki ödeme ${session.clock.shortDateForDayNumber(offer.nextPaymentDay)}'
        : '';
    return '$amount / ay$next';
  }
}

class _OfferRow extends StatelessWidget {
  const _OfferRow({
    required this.offer,
    required this.onAccept,
    required this.onReject,
    required this.onCounter,
  });

  final ListingOffer offer;
  final VoidCallback onAccept;
  final VoidCallback onReject;
  final VoidCallback onCounter;

  @override
  Widget build(BuildContext context) {
    final pending = offer.isPending;
    final (label, fg, bg) = switch (offer.status) {
      'accepted' => ('Kabul edildi', const Color(0xFF1F7A4D), const Color(0xFFDDF3E7)),
      'rejected' => ('Reddedildi', const Color(0xFFB4453C), const Color(0xFFFBE3E1)),
      'terminated' => ('Sonlandı', const Color(0xFF7A6A3A), const Color(0xFFF1E6C4)),
      _ => ('Bekliyor', const Color(0xFF9A7400), sbYellowSoft),
    };
    final amount = '${formatMoney(offer.amountKurus, whole: true)}${offer.kind == 'kira' ? ' / ay' : ''}';
    final palette = avatarPalette(offer.npcId);
    return Padding(
      key: Key('listing_offer_${offer.id}'),
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              InitialsAvatar(name: offer.npcName, size: 28, background: palette.$1, foreground: palette.$2),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(offer.npcName, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF1F1B0C)), maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 3),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
                      child: Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: fg)),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Text(amount, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF1F1B0C))),
            ],
          ),
          if (pending) ...[
            const SizedBox(height: 7),
            Row(
              children: [
                Expanded(child: _OfferActionButton(key: Key('offer_reject_${offer.id}'), label: 'Reddet', color: const Color(0xFFB4453C), onTap: onReject)),
                const SizedBox(width: 5),
                Expanded(child: _OfferActionButton(key: Key('offer_counter_${offer.id}'), label: 'Pazarlık', color: const Color(0xFF9A7400), onTap: onCounter)),
                const SizedBox(width: 5),
                Expanded(child: _OfferActionButton(key: Key('offer_accept_${offer.id}'), label: 'Kabul Et', color: Colors.white, background: sbInk, onTap: onAccept)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _OfferActionButton extends StatelessWidget {
  const _OfferActionButton({super.key, required this.label, required this.color, required this.onTap, this.background});

  final String label;
  final Color color;
  final Color? background;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: background ?? Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            border: background == null ? Border.all(color: color.withValues(alpha: 0.35)) : null,
          ),
          child: Text(label, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: color)),
        ),
      ),
    );
  }
}

class _OfferCounterSheet extends ConsumerStatefulWidget {
  const _OfferCounterSheet({required this.listing, required this.offer});

  final OwnListing listing;
  final ListingOffer offer;

  @override
  ConsumerState<_OfferCounterSheet> createState() => _OfferCounterSheetState();
}

class _OfferCounterSheetState extends ConsumerState<_OfferCounterSheet> {
  late final TextEditingController _ctrl = TextEditingController(
    text: editableTl((widget.listing.priceKurus + widget.offer.amountKurus) ~/ 2),
  );
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final value = parseTlToKurus(_ctrl.text);
    if (value == null) {
      setState(() => _error = 'Geçerli bir tutar gir (ör. 24000).');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref.read(gameSessionProvider.notifier).counterListingOffer(
          listingId: widget.listing.id,
          offerId: widget.offer.id,
          counterKurus: value,
        );
    if (!mounted) return;
    if (result.ok) {
      Navigator.of(context).pop(result.message);
    } else {
      setState(() {
        _busy = false;
        _error = result.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final suffix = widget.listing.kind == 'kira' ? ' / ay' : '';
    return SoftSheetBody(
      title: 'Karşı Teklif',
      subtitle: '${widget.offer.npcName} ${formatMoney(widget.offer.amountKurus, whole: true)}$suffix teklif etti; '
          'ilan fiyatı ${formatMoney(widget.listing.priceKurus, whole: true)}$suffix.',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('counter_amount_field'),
            controller: _ctrl,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: widget.listing.kind == 'kira' ? 'Aylık karşı teklif (₺)' : 'Karşı teklif (₺)',
              prefixIcon: const Icon(Icons.sell_outlined, size: 18),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFFB4453C))),
          ],
          const SizedBox(height: 12),
          SizedBox(
            height: 44,
            child: FilledButton.icon(
              key: const Key('counter_submit'),
              onPressed: _busy ? null : _submit,
              icon: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.send_rounded, size: 17),
              label: const Text('Karşı Teklifi Gönder', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
              style: FilledButton.styleFrom(backgroundColor: sbInk, foregroundColor: sbYellow, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
            ),
          ),
        ],
      ),
    );
  }
}

class _KindChip extends StatelessWidget {
  const _KindChip({super.key, required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? sbInk : Colors.white,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: selected ? sbInk : const Color(0xFFE0D6B4)),
        ),
        child: Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: selected ? sbYellow : sbInk)),
      ),
    );
  }
}
