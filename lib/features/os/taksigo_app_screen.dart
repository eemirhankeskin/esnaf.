import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../core/money.dart';
import '../../domain/commands/map_commands.dart';
import '../../domain/map/map_travel.dart';
import '../shared/soft_widgets.dart';
import 'travel_destinations.dart';

const _tgDark = Color(0xFF14171C);
const _tgYellow = Color(0xFFFFC400);
const _tgInk = Color(0xFF181C22);
const _tgMuted = Color(0xFF6B7280);
const _tgBg = Color(0xFFF3F5F8);

/// TaksiGO uygulaması: hedefini seç, taksi çağır. Taksi km başına toplu
/// taşımadan daha pahalıdır ama daha hızlı ulaştırır.
class TaksigoAppScreen extends ConsumerStatefulWidget {
  const TaksigoAppScreen({super.key, required this.session});
  final GameSession session;

  @override
  ConsumerState<TaksigoAppScreen> createState() => _TaksigoAppScreenState();
}

class _TaksigoAppScreenState extends ConsumerState<TaksigoAppScreen> {
  String? _selectedId;
  String _pay = MapCommands.payCash;
  bool _busy = false;

  Future<void> _run(Future<dynamic> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    final result = await action();
    if (!mounted) return;
    setState(() => _busy = false);
    showAppSnack(context, result.message, error: !result.ok);
  }

  void _callTaxi(TravelDestination dest) {
    _run(
      () => ref.read(gameSessionProvider.notifier).startTravelToPoint(
            targetId: dest.id,
            targetName: dest.name,
            lat: dest.lat,
            lon: dest.lon,
            mode: 'taxi',
            paymentMethod: _pay,
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull ?? widget.session;
    final state = session.state;
    final content = session.content;
    final wm = state.worldMap;
    final destinations = travelDestinations(state, content);
    final selected = destinations.where((d) => d.id == _selectedId).firstOrNull;
    final hasActiveCard = state.banking.cards.any((c) => c.isActive);
    final pay = _pay == MapCommands.payBankCard && !hasActiveCard ? MapCommands.payCash : _pay;
    final taxiQuote = selected == null
        ? null
        : MapTravelMath.quote('taxi', wm.lat, wm.lon, selected.lat, selected.lon);
    final transitQuote = selected == null
        ? null
        : MapTravelMath.quote('transit', wm.lat, wm.lon, selected.lat, selected.lon);
    final inAction = state.time.isAction;

    return ColoredBox(
      color: _tgBg,
      child: Column(
        children: [
          // Koyu sarı TaksiGO başlığı
          Container(
            margin: const EdgeInsets.fromLTRB(14, 12, 14, 4),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: _tgDark,
              borderRadius: BorderRadius.circular(22),
              boxShadow: const [BoxShadow(color: Color(0x3314171C), blurRadius: 18, offset: Offset(0, 8))],
            ),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(color: _tgYellow, borderRadius: BorderRadius.circular(14)),
                  child: const Icon(Icons.local_taxi_rounded, size: 26, color: _tgDark),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('TaksiGO', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: -0.4)),
                      SizedBox(height: 2),
                      Text(
                        'Kadıköy’de 7/24 taksi · daha hızlı ama km başına daha pahalı',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFFB8C0CC), height: 1.3),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 20),
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFE4E8EE)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('Ödeme', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900, color: _tgInk)),
                      const SizedBox(height: 3),
                      Text(
                        hasActiveCard ? 'Taksi ücretini nakit veya banka kartıyla öde.' : 'Taksi ücretini nakit öde. Kart için aktif banka kartın yok.',
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: _tgMuted, height: 1.35),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _PayChip(
                              key: const Key('taksigo_pay_cash'),
                              label: 'Nakit',
                              icon: Icons.payments_rounded,
                              selected: pay == MapCommands.payCash,
                              onTap: () => setState(() => _pay = MapCommands.payCash),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _PayChip(
                              key: const Key('taksigo_pay_card'),
                              label: 'Banka Kartı',
                              icon: Icons.credit_card_rounded,
                              selected: pay == MapCommands.payBankCard,
                              onTap: hasActiveCard ? () => setState(() => _pay = MapCommands.payBankCard) : null,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFE4E8EE)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('Nereye gidiyoruz?', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900, color: _tgInk)),
                      const SizedBox(height: 3),
                      const Text('Hedefini seç, taksi seni doğrudan götürsün.', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: _tgMuted, height: 1.35)),
                      const SizedBox(height: 8),
                      for (var i = 0; i < destinations.length; i++) ...[
                        if (i > 0) const Divider(height: 1, color: Color(0xFFEDF0F4)),
                        _TaksiDestinationRow(
                          key: Key('taksigo_dest_${destinations[i].id}'),
                          destination: destinations[i],
                          distanceKm: MapTravelMath.distanceKm(
                            wm.lat,
                            wm.lon,
                            destinations[i].lat,
                            destinations[i].lon,
                          ),
                          selected: destinations[i].id == _selectedId,
                          onTap: () => setState(() => _selectedId = destinations[i].id),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (selected != null && taxiQuote != null && transitQuote != null)
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: Color(0xFFE1E5EC))),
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
                            Text(selected.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: _tgInk), maxLines: 1, overflow: TextOverflow.ellipsis),
                            const SizedBox(height: 2),
                            Text(
                              'Taksi ile ${formatMoney(taxiQuote.costForPayment(pay), whole: true)} · ${taxiQuote.minutes} dk (${taxiQuote.waitMinutes} dk bekleme)',
                              key: const Key('taksigo_quote'),
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _tgInk),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Toplu taşıma ${formatMoney(transitQuote.costKurus, whole: true)} · ${transitQuote.minutes} dk · daha yavaş',
                              key: const Key('taksigo_compare'),
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _tgMuted),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilledButton.icon(
                        key: const Key('taksigo_go_button'),
                        onPressed: inAction || _busy ? null : () => _callTaxi(selected),
                        icon: const Icon(Icons.local_taxi_rounded, size: 17),
                        label: Text(
                          inAction ? 'Yolculuk sürüyor' : 'Taksi Çağır',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: _tgYellow,
                          foregroundColor: _tgDark,
                          disabledBackgroundColor: const Color(0xFFE6E1C4),
                          disabledForegroundColor: _tgMuted,
                          minimumSize: const Size(0, 48),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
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

class _PayChip extends StatelessWidget {
  const _PayChip({super.key, required this.label, required this.icon, required this.selected, required this.onTap});
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: selected ? _tgDark : (enabled ? const Color(0xFFF4F6F9) : const Color(0xFFF0F1F3)),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: selected ? _tgDark : const Color(0xFFE1E5EC)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 17, color: selected ? _tgYellow : (enabled ? _tgInk : const Color(0xFFA5ACB8))),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: selected ? Colors.white : (enabled ? _tgInk : const Color(0xFFA5ACB8)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TaksiDestinationRow extends StatelessWidget {
  const _TaksiDestinationRow({
    super.key,
    required this.destination,
    required this.distanceKm,
    required this.selected,
    required this.onTap,
  });

  final TravelDestination destination;
  final double distanceKm;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(
          color: selected ? _tgYellow.withValues(alpha: 0.18) : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: selected ? _tgDark : const Color(0xFFF0F2F6),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(destination.icon, size: 19, color: selected ? _tgYellow : _tgMuted),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    destination.name,
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: _tgInk),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 1),
                  Text(
                    '${destination.subtitle} · ${distanceKm.toStringAsFixed(1)} km',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _tgMuted),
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
              color: selected ? _tgDark : const Color(0xFFB3BAC5),
            ),
          ],
        ),
      ),
    );
  }
}
