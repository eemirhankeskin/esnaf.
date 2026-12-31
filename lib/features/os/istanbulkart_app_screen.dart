import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../core/money.dart';
import '../../domain/commands/map_commands.dart';
import '../../domain/map/map_travel.dart';
import '../shared/purchase_sheet.dart';
import '../shared/soft_widgets.dart';
import 'travel_destinations.dart';

const _ikRed = Color(0xFFD32F2F);
const _ikRedDark = Color(0xFF9A1B1B);
const _ikInk = Color(0xFF1B2430);
const _ikMuted = Color(0xFF6B7685);
const _ikBg = Color(0xFFF7F5F2);

/// İstanbulkart uygulaması: bakiye yükleme, abonman satın alma ve seçilen
/// hedefe toplu taşımayla doğrudan yolculuk.
class IstanbulkartAppScreen extends ConsumerStatefulWidget {
  const IstanbulkartAppScreen({super.key, required this.session});
  final GameSession session;

  @override
  ConsumerState<IstanbulkartAppScreen> createState() => _IstanbulkartAppScreenState();
}

class _IstanbulkartAppScreenState extends ConsumerState<IstanbulkartAppScreen> {
  static const _topUpAmounts = <int>[5000, 10000, 25000, 50000];
  String? _selectedId;
  bool _busy = false;

  Future<void> _run(Future<dynamic> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    final result = await action();
    if (!mounted) return;
    setState(() => _busy = false);
    showAppSnack(context, result.message, error: !result.ok);
  }

  Future<void> _topUp(int kurus) async {
    final session = ref.read(gameSessionProvider).valueOrNull ?? widget.session;
    final choice = await showPurchaseSheet(
      context: context,
      title: 'İstanbulkart Yükleme',
      subtitle: '${kurus ~/ 100} TL bakiye yükle',
      amountKurus: kurus,
      state: session.state,
      content: session.content,
    );
    if (choice == null || !mounted) return;
    await _run(() => ref.read(gameSessionProvider.notifier).topUpTransitCard(kurus, cardId: choice.cardId));
  }

  Future<void> _buyAbonman() async {
    final session = ref.read(gameSessionProvider).valueOrNull ?? widget.session;
    final choice = await showPurchaseSheet(
      context: context,
      title: 'İstanbulkart Abonman',
      subtitle: '${MapTravelMath.abonmanDays} gün boyunca toplu taşıma ücretsiz',
      amountKurus: MapTravelMath.abonmanPriceKurus,
      state: session.state,
      content: session.content,
    );
    if (choice == null || !mounted) return;
    await _run(() => ref.read(gameSessionProvider.notifier).buyAbonman(cardId: choice.cardId));
  }

  void _go(TravelDestination dest, bool abonmanActive) {
    _run(
      () => ref.read(gameSessionProvider.notifier).startTravelToPoint(
            targetId: dest.id,
            targetName: dest.name,
            lat: dest.lat,
            lon: dest.lon,
            mode: 'transit',
            paymentMethod: abonmanActive ? MapCommands.payAbonman : MapCommands.payTransitCard,
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull ?? widget.session;
    final state = session.state;
    final content = session.content;
    final wm = state.worldMap;
    final today = state.currentDayNumber;
    final abonmanActive = wm.hasAbonmanOn(today);
    final remainingDays = wm.abonmanRemainingDays(today);
    final destinations = travelDestinations(state, content);
    final selected = destinations.where((d) => d.id == _selectedId).firstOrNull;
    final quote = selected == null
        ? null
        : MapTravelMath.quote('transit', wm.lat, wm.lon, selected.lat, selected.lon);
    final fare = quote == null
        ? 0
        : abonmanActive
            ? 0
            : quote.costForPayment(MapCommands.payTransitCard);
    final insufficient = !abonmanActive && quote != null && wm.istanbulKartKurus < fare;
    final inAction = state.time.isAction;

    return ColoredBox(
      color: _ikBg,
      child: Column(
        children: [
          // Kırmızı kart başlığı
          Container(
            margin: const EdgeInsets.fromLTRB(14, 12, 14, 4),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [_ikRed, _ikRedDark],
              ),
              boxShadow: const [BoxShadow(color: Color(0x40B71C1C), blurRadius: 18, offset: Offset(0, 8))],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(11)),
                      child: const Icon(Icons.directions_transit_rounded, size: 21, color: Colors.white),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('İstanbulkart', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Colors.white)),
                          Text('Şehrin kartı cebinde', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFFFADCDC))),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: abonmanActive ? const Color(0xFF2E7D32) : Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        abonmanActive ? 'Abonman · $remainingDays gün' : 'Abonman yok',
                        key: const Key('istanbulkart_abonman_status'),
                        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Colors.white),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                const Text('Kart bakiyesi', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFFFADCDC))),
                const SizedBox(height: 2),
                Text(
                  formatMoney(wm.istanbulKartKurus, whole: true),
                  key: const Key('istanbulkart_balance'),
                  style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: Colors.white, height: 1.05),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 20),
              children: [
                _SectionCard(
                  title: 'Bakiye Yükle',
                  subtitle: 'Tutar kasadan düşülür, karta anında yüklenir.',
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final amount in _topUpAmounts)
                        _AmountChip(
                          key: Key('istanbulkart_topup_${amount ~/ 100}'),
                          label: '${amount ~/ 100} TL',
                          onTap: _busy || inAction ? null : () => _topUp(amount),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                _SectionCard(
                  title: 'Abonman',
                  subtitle: '${formatMoney(MapTravelMath.abonmanPriceKurus, whole: true)} · ${MapTravelMath.abonmanDays} gün boyunca toplu taşıma ücretsiz.',
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          abonmanActive
                              ? 'Abonmanın $remainingDays gün daha geçerli. Uzatırsan süre eklenir.'
                              : 'Sık seyahat ediyorsan abonman almak daha avantajlı.',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _ikMuted, height: 1.35),
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilledButton(
                        key: const Key('istanbulkart_abonman_buy'),
                        onPressed: _busy || inAction ? null : _buyAbonman,
                        style: FilledButton.styleFrom(
                          backgroundColor: _ikRed,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: const Color(0xFFD9B4B4),
                          minimumSize: const Size(0, 44),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                        ),
                        child: Text(
                          abonmanActive ? 'Uzat' : 'Abonman Yap',
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                _SectionCard(
                  title: 'Nereye gidiyoruz?',
                  subtitle: abonmanActive
                      ? 'Abonmanın aktif; hedefini seç ve ücretsiz bin.'
                      : 'Hedefini seç, İstanbulkart bakiyenle doğrudan git.',
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Column(
                    children: [
                      for (var i = 0; i < destinations.length; i++) ...[
                        if (i > 0) const Divider(height: 1, color: Color(0xFFEDEFF3)),
                        _DestinationRow(
                          key: Key('istanbulkart_dest_${destinations[i].id}'),
                          destination: destinations[i],
                          distanceKm: MapTravelMath.distanceKm(
                            wm.lat,
                            wm.lon,
                            destinations[i].lat,
                            destinations[i].lon,
                          ),
                          selected: destinations[i].id == _selectedId,
                          accent: _ikRed,
                          onTap: () => setState(() => _selectedId = destinations[i].id),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (selected != null && quote != null)
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: Color(0xFFE6E1DA))),
                boxShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 14, offset: Offset(0, -4))],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(selected.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: _ikInk), maxLines: 1, overflow: TextOverflow.ellipsis),
                            const SizedBox(height: 2),
                            Text(
                              abonmanActive
                                  ? 'Abonman ile · ${quote.minutes} dk${quote.transfers > 0 ? ' · ${quote.transfers} aktarma' : ''}'
                                  : 'İstanbulkart ile ${formatMoney(fare, whole: true)} · ${quote.minutes} dk${quote.transfers > 0 ? ' · ${quote.transfers} aktarma' : ''}',
                              key: const Key('istanbulkart_quote'),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: insufficient ? const Color(0xFFB3261E) : _ikMuted,
                              ),
                            ),
                            if (insufficient)
                              const Padding(
                                padding: EdgeInsets.only(top: 2),
                                child: Text(
                                  'Bakiye yetersiz. Yukarıdan para yükleyebilir veya abonman alabilirsin.',
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFFB3261E)),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilledButton.icon(
                        key: const Key('istanbulkart_go_button'),
                        onPressed: inAction || _busy ? null : () => _go(selected, abonmanActive),
                        icon: const Icon(Icons.directions_transit_rounded, size: 17),
                        label: Text(
                          inAction ? 'Yolculuk sürüyor' : 'Yola Çık',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: _ikRed,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: const Color(0xFFD9B4B4),
                          minimumSize: const Size(0, 48),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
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

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.subtitle,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final String title;
  final String subtitle;
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFEBE6DF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900, color: _ikInk)),
          const SizedBox(height: 3),
          Text(subtitle, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: _ikMuted, height: 1.35)),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _AmountChip extends StatelessWidget {
  const _AmountChip({super.key, required this.label, required this.onTap});
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 44,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: enabled ? const Color(0xFFFDECEC) : const Color(0xFFF1F1F1),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: enabled ? const Color(0xFFF2C4C4) : const Color(0xFFE3E3E3)),
        ),
        child: Text(
          label,
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: enabled ? _ikRedDark : _ikMuted),
        ),
      ),
    );
  }
}

class _DestinationRow extends StatelessWidget {
  const _DestinationRow({
    super.key,
    required this.destination,
    required this.distanceKm,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final TravelDestination destination;
  final double distanceKm;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.07) : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: selected ? accent : const Color(0xFFF2EFEA),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(destination.icon, size: 19, color: selected ? Colors.white : _ikMuted),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    destination.name,
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: selected ? accent : _ikInk),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 1),
                  Text(
                    '${destination.subtitle} · ${distanceKm.toStringAsFixed(1)} km',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _ikMuted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              selected ? Icons.check_circle_rounded : Icons.chevron_right_rounded,
              size: 21,
              color: selected ? accent : const Color(0xFFB3B9C2),
            ),
          ],
        ),
      ),
    );
  }
}
