import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../domain/health/sleep_math.dart';
import '../shared/soft_widgets.dart';

/// Sağlık uygulaması: şimdilik uyku ve uyku verimi takibi.
/// Diğer sağlık özellikleri (beslenme, adım, alışkanlıklar) sonra eklenecek.
class HealthAppScreen extends ConsumerWidget {
  const HealthAppScreen({super.key, required this.session});

  final GameSession session;

  Future<void> _sleep(BuildContext context, WidgetRef ref) async {
    final result = await ref.read(gameSessionProvider.notifier).startSleep();
    if (!context.mounted) return;
    showAppSnack(context, result.message, error: !result.ok);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(gameSessionProvider).valueOrNull ?? session;
    final state = s.state;
    final player = state.social.player;
    final time = state.time;
    final sleepAction = time.activeActionId == 'sleep';
    final efficiencyBps = SleepMath.efficiencyBpsFor(player.lastSleepMinutes);
    final efficiencyPct = efficiencyBps ~/ 100;
    final rested = SleepMath.isRested(player.lastSleepMinutes);
    const pink = Color(0xFFFF8CA8);
    const card = Color(0xFF1E1824);

    return ColoredBox(
      color: const Color(0xFF120E16),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF3B1F33), Color(0xFF1E1824)]),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [Color(0xFFD64569), pink]),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(sleepAction ? Icons.bedtime_rounded : Icons.favorite_rounded, color: Colors.white, size: 22),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Sağlık', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: Colors.white)),
                          Text('Uyku ve dinlenme', style: TextStyle(fontSize: 11, color: Color(0xFFB8B0C2))),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(99)),
                      child: Text(time.label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Colors.white)),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  sleepAction
                      ? 'Uyuyorsun · kalan ${time.remainingActionLabel}'
                      : (rested ? 'İyi uyudun · işte tam verimle çalışırsın' : 'Az uyudun · işte verimin %$efficiencyPct’e düştü'),
                  key: const Key('health_sleep_status'),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: sleepAction ? pink : (rested ? const Color(0xFF8DE0B0) : const Color(0xFFFFC777)),
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  sleepAction
                      ? 'Sabah 06:05–06:40 arasında uyanacaksın. Uyku süresi boyunca saat hızla ilerler.'
                      : rested
                          ? 'Günde en az ${SleepMath.fullSleepMinutes ~/ 60} saat uyku tam verim için yeterli.'
                          : 'Tam verim için en az ${SleepMath.fullSleepMinutes ~/ 60} saat uyumalısın. Uyku verimi işteki günlük kazancını da etkiler.',
                  style: const TextStyle(fontSize: 11.5, height: 1.4, color: Color(0xFFB8B0C2)),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: _HealthStat(label: 'Uyku verimi', value: '%$efficiencyPct', valueKey: const Key('health_sleep_efficiency'))),
                    Expanded(child: _HealthStat(label: 'Son uyku', value: SleepMath.durationLabel(player.lastSleepMinutes), valueKey: const Key('health_sleep_duration'))),
                    Expanded(child: _HealthStat(label: 'Enerji', value: '${player.energy}', valueKey: const Key('health_energy'))),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(18), border: Border.all(color: Colors.white.withValues(alpha: 0.06))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    Icon(Icons.bedtime_outlined, size: 19, color: pink),
                    SizedBox(width: 7),
                    Text('Uyu', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, color: Colors.white)),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Uyu’ya bastığında karakter sabaha (06:05–06:40 arası değişken) kadar uyur. Uyumak için bir evin olmalı; haritadan ev kirala ya da satın al.',
                  style: TextStyle(fontSize: 11, height: 1.4, color: Color(0xFFB8B0C2)),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  key: const Key('health_sleep_button'),
                  onPressed: s.busy || time.isAction ? null : () => _sleep(context, ref),
                  icon: Icon(sleepAction ? Icons.bedtime_rounded : Icons.nightlight_round, size: 18),
                  label: Text(
                    sleepAction ? 'Uyuyorsun…' : 'Uyu · sabaha kadar',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFD64569),
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: const Color(0xFF3A2A36),
                    disabledForegroundColor: const Color(0xFF9A8FA4),
                    minimumSize: const Size(0, 46),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(18), border: Border.all(color: Colors.white.withValues(alpha: 0.06))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Diğer Sağlık Özellikleri', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: Colors.white)),
                const SizedBox(height: 5),
                const Text(
                  'Beslenme, adım sayısı ve yaşam alışkanlıkları sonraki güncellemelerde eklenecek.',
                  style: TextStyle(fontSize: 11, height: 1.4, color: Color(0xFF8F8799)),
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: player.energy / 100,
                  backgroundColor: Colors.white.withValues(alpha: 0.08),
                  color: const Color(0xFFFF8CA8),
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(99),
                ),
                const SizedBox(height: 5),
                Text('Enerji ${player.energy}/100 · Moral ${player.morale}/100', style: const TextStyle(fontSize: 10.5, color: Color(0xFF8F8799))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HealthStat extends StatelessWidget {
  const _HealthStat({required this.label, required this.value, this.valueKey});

  final String label;
  final String value;
  final Key? valueKey;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: Color(0xFF9A8FA4))),
        const SizedBox(height: 2),
        Text(
          value,
          key: valueKey,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: Colors.white),
        ),
      ],
    );
  }
}
