import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../core/game_clock.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/commands/time_commands.dart';
import '../../domain/entities/social.dart';
import '../../domain/social/social_ops.dart';
import '../chat/chat_thread_screen.dart';
import '../os/os_router.dart';
import '../shared/soft_widgets.dart';

/// Yaşam sekmesi: oyuncunun enerjisi, morali, sosyal ihtiyacı, günlük zaman blokları
/// ve yakın çevresiyle ilişkileri.
class LifeScreen extends ConsumerStatefulWidget {
  const LifeScreen({super.key, required this.session});

  final GameSession session;

  @override
  ConsumerState<LifeScreen> createState() => _LifeScreenState();
}

class _LifeScreenState extends ConsumerState<LifeScreen> {
  Future<void> _rest() async {
    final result = await ref.read(gameSessionProvider.notifier).restAtHome();
    if (!mounted) return;
    showAppSnack(context, result.message, error: !result.ok);
  }

  Future<void> _sleep() async {
    final result = await ref.read(gameSessionProvider.notifier).startSleep();
    if (!mounted) return;
    showAppSnack(context, result.message, error: !result.ok);
  }

  void _findHome(GameSession session) {
    final content = session.content;
    final candidates = content.buildings.where((b) => b.kind == 'ev' || b.kind == 'daire').toList();
    if (candidates.isEmpty) return;
    candidates.sort((a, b) {
      final da = (a.lat - 40.99).abs() + (a.lon - 29.03).abs();
      final db = (b.lat - 40.99).abs() + (b.lon - 29.03).abs();
      return da.compareTo(db);
    });
    final home = candidates.first;
    OsRouter.openMap(MapOpenTarget(
      id: home.id,
      name: home.name,
      lat: home.lat,
      lon: home.lon,
      isBuilding: true,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull ?? widget.session;
    final s = session.state;
    final content = session.content;
    final clock = session.clock;
    final home = TimeCommands.homeFor(s, content);
    final player = s.social.player;
    final upcoming = clock.dateForUpcoming(s.day);
    final closeNpcs = content.npcs.where((n) => n.category == 'aile' || n.category == 'sosyal').toList();
    final busy = session.busy;
    final noTime = player.timeSlotsLeft <= 0;

    return ListView(
      padding: const EdgeInsets.only(bottom: 170),
      children: [
        PageHeader(
          eyebrow: '${s.company.name}  ·  ${clock.dayWithWeekday(upcoming)}',
          title: 'Merhaba, ${player.name}',
          useDisplayStyle: true,
          trailing: InitialsAvatar(name: player.name, size: 46),
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 12),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SoftCard(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(child: Text('Bugün', style: AppText.cardTitle)),
                        SoftPill(clock.upcomingShortDate(s.day)),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(child: Text('Kalan zaman', style: AppText.small)),
                        Text('${player.timeSlotsLeft} / ${PlayerState.maxTimeSlots} blok', style: AppText.bodyStrong),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        for (var i = 0; i < PlayerState.maxTimeSlots; i++) ...[
                          if (i > 0) const SizedBox(width: 6),
                          Expanded(
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              height: 10,
                              decoration: BoxDecoration(
                                color: i < player.timeSlotsLeft ? AppColors.primary : const Color(0xFFE1E8F3),
                                borderRadius: BorderRadius.circular(99),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Sohbet, aile ziyareti ve dinlenme birer zaman bloğu harcar. Sipariş, fiyat ve kredi işlemleri zaman harcamaz.',
                      style: AppText.small,
                    ),
                    const SizedBox(height: 16),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: ProgressStat(
                            label: 'Enerji',
                            progress: player.energy / 100,
                            color: player.energy < 25 ? AppColors.warning : AppColors.primary,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: ProgressStat(
                            label: 'Moral',
                            progress: player.morale / 100,
                            color: player.morale < 35 ? AppColors.warning : AppColors.primary,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: ProgressStat(
                            label: 'Sosyal ihtiyaç',
                            progress: player.socialNeed / 100,
                            color: player.socialNeed < 35 ? AppColors.warning : AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              SoftCard(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('Günlük plan', style: AppText.cardTitle),
                    const SizedBox(height: 4),
                    Text(
                      noTime
                          ? 'Bugünlük zamanın doldu; biraz bekle, yeni gün otomatik başlar.'
                          : 'Bugün için ${player.timeSlotsLeft} zaman bloğun var.',
                      style: AppText.small,
                    ),
                    const SizedBox(height: 12),
                    SoftButton(
                      key: const Key('rest_at_home_button'),
                      label: 'Evde dinlen · 1 zaman bloğu',
                      icon: Icons.weekend_outlined,
                      variant: SoftButtonVariant.secondary,
                      expand: true,
                      onPressed: busy || noTime ? null : _rest,
                    ),
                    const SizedBox(height: 8),
                    SoftButton(
                      key: const Key('sleep_button'),
                      label: s.time.isAction ? 'Eylem sürüyor…' : 'Uyu · sabaha kadar',
                      icon: Icons.bedtime_outlined,
                      variant: SoftButtonVariant.secondary,
                      expand: true,
                      onPressed: busy || s.time.isAction ? null : _sleep,
                    ),
                    if (home == null) ...[
                      const SizedBox(height: 10),
                      Container(
                        key: const Key('home_required_card'),
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                        decoration: BoxDecoration(color: AppColors.warningSoft, borderRadius: BorderRadius.circular(14)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(Icons.home_work_outlined, size: 17, color: AppColors.warning),
                                SizedBox(width: 7),
                                Expanded(
                                  child: Text(
                                    'Evsizsin. Uyuyabilmek için haritadan bir ev kiralamalı ya da satın almalısın.',
                                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.warning, height: 1.35),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            SoftButton(
                              key: const Key('open_home_map_button'),
                              label: 'Ev Kirala / Satın Al',
                              icon: Icons.map_outlined,
                              dense: true,
                              variant: SoftButtonVariant.secondary,
                              expand: true,
                              onPressed: () => _findHome(session),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              SectionHeader(
                title: 'Yakınların',
                trailing: Text('${closeNpcs.length} kişi', style: AppText.small),
              ),
              SoftCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                child: Column(
                  children: [
                    for (var i = 0; i < closeNpcs.length; i++) ...[
                      if (i > 0) const SoftRowDivider(vertical: 0),
                      _CloseNpcRow(
                        npcName: closeNpcs[i].name,
                        role: closeNpcs[i].role,
                        state: SocialOps.viewNpc(s, closeNpcs[i]),
                        lastSeenLabel: _lastSeenLabel(clock, SocialOps.viewNpc(s, closeNpcs[i])),
                        onTap: () => openChatThread(context, closeNpcs[i].id),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Yakınlarınla sohbet etmek ve vakit geçirmek ilişkini güçlendirir. Uzun süre ilgilenmezsen zamanla zayıflar.',
                style: AppText.small,
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _lastSeenLabel(GameClock clock, NpcState npc) {
    if (npc.lastInteractionDay == 0) return 'Henüz görüşmediniz';
    return 'Son görüşme: ${clock.shortDateForDayNumber(npc.lastInteractionDay)}';
  }
}

class _CloseNpcRow extends StatelessWidget {
  const _CloseNpcRow({
    required this.npcName,
    required this.role,
    required this.state,
    required this.lastSeenLabel,
    required this.onTap,
  });

  final String npcName;
  final String role;
  final NpcState state;
  final String lastSeenLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = (state.relationship / 100).clamp(0.0, 1.0).toDouble();
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 2),
        child: Row(
          children: [
            InitialsAvatar(name: npcName, size: 42),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$npcName · $role', style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Text(lastSeenLabel, style: AppText.small, maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: p,
                      minHeight: 6,
                      backgroundColor: const Color(0xFFE1E8F3),
                      valueColor: const AlwaysStoppedAnimation<Color>(AppColors.primary),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            SoftPill('%${state.relationship}', padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5), fontSize: 11),
            const SizedBox(width: 2),
            const Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}
