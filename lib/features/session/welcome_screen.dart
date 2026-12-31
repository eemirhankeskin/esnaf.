import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/providers.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/repositories/game_repositories.dart';
import '../shared/pixel_illustration.dart';
import '../shared/soft_widgets.dart';
import 'start_profile_sheet.dart';

class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  int? _busySlot;

  Future<void> _load(int slotId) async {
    if (_busySlot != null) return;
    setState(() => _busySlot = slotId);
    final controller = ref.read(gameSessionProvider.notifier);
    final result = await controller.loadSlot(slotId);
    if (!mounted) return;
    setState(() => _busySlot = null);
    if (!result.ok) {
      showAppSnack(context, result.message, error: true);
    } else if (result.message.contains('kurtarıldı')) {
      showAppSnack(context, result.message);
    }
  }

  Future<void> _startNew(int slotId, DateTime startDate) async {
    if (_busySlot != null) return;
    final profile = await showStartProfileSheet(context: context, gameStartDate: startDate);
    if (profile == null || !mounted) return;
    setState(() => _busySlot = slotId);
    final controller = ref.read(gameSessionProvider.notifier);
    final result = await controller.newGame(
      slotId,
      name: profile.fullName,
      firstName: profile.firstName,
      lastName: profile.lastName,
      birthDate: profile.birthDateIso,
    );
    if (!mounted) return;
    setState(() => _busySlot = null);
    if (!result.ok) {
      showAppSnack(context, result.message, error: true);
    } else if (result.message.contains('kurtarıldı')) {
      showAppSnack(context, result.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final slotsAsync = ref.watch(saveSlotsProvider);
    final content = ref.watch(gameContentProvider).valueOrNull;
    final startDate = content == null
        ? DateTime.now()
        : DateTime.utc(content.newGame.startYear, content.newGame.startMonth, content.newGame.startDay);
    return Scaffold(
      backgroundColor: AppColors.bgTop,
      body: SoftGradient(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 36),
                children: [
                  Row(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: const [BoxShadow(color: Color(0x28506B8F), blurRadius: 18, offset: Offset(0, 8))],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: const PixelIllustration(
                            assetName: 'app_icon.png',
                            fallbackIcon: Icons.chair_rounded,
                            width: 48,
                            height: 48,
                            fallbackCircle: false,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'esnaf.',
                              style: TextStyle(fontSize: 27, fontWeight: FontWeight.w900, height: 1.0, letterSpacing: -0.9, color: AppColors.text),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'İş ve Yaşam Simülasyonu',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textSecondary, letterSpacing: 0.4),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  const Text('Merhaba, Patron', style: AppText.display),
                  const SizedBox(height: 8),
                  Text(
                    'Küçük bir marketle başla; işini büyüt, ilişkiler kur, kendi hayatını kur.',
                    style: AppText.body.copyWith(color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 22),
                  const _IntroCard(),
                  const SizedBox(height: 8),
                  const SectionHeader(title: 'Kayıtların'),
                  slotsAsync.when(
                    loading: () => const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: Center(child: CircularProgressIndicator(strokeWidth: 2.4, color: AppColors.primary)),
                    ),
                    error: (error, _) => SoftCard(
                      child: SoftEmptyState(
                        icon: Icons.folder_off_rounded,
                        title: 'Kayıtlar okunamadı',
                        body: error.toString(),
                        action: SoftButton(label: 'Tekrar Dene', variant: SoftButtonVariant.secondary, onPressed: () => ref.invalidate(saveSlotsProvider)),
                      ),
                    ),
                    data: (slots) {
                      final bySlot = {for (final s in slots) s.slotId: s};
                      return Column(
                        children: [
                          for (var id = 1; id <= 3; id++)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: _SlotCard(
                                slotId: id,
                                summary: bySlot[id],
                                busy: _busySlot == id,
                                disabled: _busySlot != null && _busySlot != id,
                                onTap: () => bySlot[id] == null
                                    ? _startNew(id, startDate)
                                    : _load(id),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.lock_outline_rounded, size: 14, color: AppColors.textMuted),
                        SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Çevrimdışı çalışır  ·  Her işlem otomatik kaydedilir',
                            style: AppText.small,
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _IntroCard extends StatelessWidget {
  const _IntroCard();

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 12),
          const Center(
            child: PixelIllustration(
              assetName: 'binalar/store_market.png',
              fallbackIcon: Icons.storefront_rounded,
              width: 236,
              height: 149.5,
              fallbackCircle: false,
            ),
          ),
          const SizedBox(height: 12),
          const Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Küçük Market', style: AppText.cardTitle),
                    SizedBox(height: 3),
                    Text('Sıfır sermaye · kuruluş kredisiyle ilk adım', style: AppText.meta),
                  ],
                ),
              ),
              SoftPill('Yeni işletme'),
            ],
          ),
          const SizedBox(height: 14),
          const Row(
            children: [
              Expanded(child: _IntroStat(label: 'Başlangıç sermayesi', value: '₺0')),
              SizedBox(width: 8),
              Expanded(child: _IntroStat(label: 'Depo kapasitesi', value: '1.000 birim')),
              SizedBox(width: 8),
              Expanded(child: _IntroStat(label: 'Başlangıç itibarı', value: '50 / 100')),
            ],
          ),
        ],
      ),
    );
  }
}

class _IntroStat extends StatelessWidget {
  const _IntroStat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(color: AppColors.surfaceMuted, borderRadius: BorderRadius.circular(16)),
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, style: AppText.numberSmall.copyWith(fontSize: 15)),
          ),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w500, color: AppColors.textSecondary), textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}

class _SlotCard extends StatelessWidget {
  const _SlotCard({
    required this.slotId,
    required this.summary,
    required this.busy,
    required this.disabled,
    required this.onTap,
  });

  final int slotId;
  final SaveSlotSummary? summary;
  final bool busy;
  final bool disabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: s != null ? AppColors.primarySoft : AppColors.surfaceMuted, borderRadius: BorderRadius.circular(16)),
            child: Icon(s != null ? Icons.storefront_rounded : Icons.add_rounded, color: s != null ? AppColors.primary : AppColors.textSecondary, size: 24),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s?.name ?? 'Boş kayıt yuvası', style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 3),
                Text(
                  s != null
                      ? '${s.dateLabel.isNotEmpty ? s.dateLabel : 'Gün ${s.day + 1}'}  ·  ${formatMoney(s.cashKurus, whole: true)} kasa'
                      : 'Yeni bir işletme kur',
                  style: AppText.small,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SoftButton(
            label: s != null ? 'Devam Et' : 'Yeni Oyun',
            dense: true,
            variant: s != null ? SoftButtonVariant.secondary : SoftButtonVariant.primary,
            icon: s != null ? Icons.play_arrow_rounded : null,
            busy: busy,
            onPressed: disabled ? null : onTap,
          ),
        ],
      ),
    );
  }
}
