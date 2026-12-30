import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../core/theme/app_theme.dart';
import '../modules/saves_screen.dart';
import '../shared/soft_widgets.dart';
import 'wallpapers.dart';

/// iOS Ayarlar benzeri uygulama: duvar kâğıdı seçimi, kayıtlar ve oturum işlemleri.
class SettingsAppScreen extends ConsumerWidget {
  const SettingsAppScreen({super.key, required this.session});

  final GameSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = session.state.phone.wallpaperId;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        const Padding(
          padding: EdgeInsets.only(left: 4, bottom: 8),
          child: Text('DUVAR KÂĞIDI', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textSecondary, letterSpacing: 0.5)),
        ),
        SizedBox(
          height: 162,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final w in wallpapers)
                  Builder(builder: (context) {
                    final selected = w.id == active;
                    return Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: GestureDetector(
                        key: Key('wallpaper_${w.id}'),
                        onTap: () async {
                          final result = await ref.read(gameSessionProvider.notifier).setWallpaper(w.id);
                          if (context.mounted && !result.ok) showAppSnack(context, result.message, error: true);
                        },
                        child: SizedBox(
                          width: 92,
                          child: Column(
                            children: [
                              Container(
                                width: 92,
                                height: 132,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(color: selected ? AppColors.primary : Colors.transparent, width: 3),
                                  boxShadow: const [BoxShadow(color: Color(0x18506B8F), blurRadius: 12, offset: Offset(0, 6))],
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(15),
                                  child: WallpaperView(
                                    wallpaperId: w.id,
                                    child: selected ? const Align(alignment: Alignment.topRight, child: Padding(padding: EdgeInsets.all(7), child: Icon(Icons.check_circle_rounded, color: AppColors.primary, size: 20))) : const SizedBox(),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 5),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(w.name, style: AppText.small.copyWith(color: AppColors.text, fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 16, 4, 8),
          child: Text('KAYITLAR VE OTURUM', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textSecondary, letterSpacing: 0.5)),
        ),
        Container(
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
          child: Column(
            children: [
              _SettingsTile(
                key: const Key('settings_saves'),
                icon: Icons.folder_open_rounded,
                iconColor: AppColors.primary,
                title: 'Kayıtlar',
                subtitle: session.name,
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SavesScreen())),
              ),
              const Divider(height: 1, indent: 56, color: AppColors.divider),
              _SettingsTile(
                key: const Key('settings_back_to_menu'),
                icon: Icons.logout_rounded,
                iconColor: AppColors.danger,
                title: 'Ana Menüye Dön',
                titleColor: AppColors.danger,
                onTap: () async {
                  final navigator = Navigator.of(context);
                  navigator.popUntil((route) => route.isFirst);
                  await ref.read(gameSessionProvider.notifier).closeSession();
                },
              ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 16, 4, 8),
          child: Text('HAKKINDA', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textSecondary, letterSpacing: 0.5)),
        ),
        Container(
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
          child: const Column(
            children: [
              _SettingsTile(icon: Icons.storefront_rounded, iconColor: AppColors.primary, title: 'Uygulama', subtitle: 'esnaf. — İş ve Yaşam Simülasyonu'),
              Divider(height: 1, indent: 56, color: AppColors.divider),
              _SettingsTile(icon: Icons.info_outline_rounded, iconColor: AppColors.textSecondary, title: 'Sürüm', subtitle: '1.4.0+6 · Çevrimdışı'),
            ],
          ),
        ),
      ],
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.title,
    this.subtitle,
    this.titleColor,
    this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final Color? titleColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(color: iconColor.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(9)),
              child: Icon(icon, size: 18, color: iconColor),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppText.bodyStrong.copyWith(color: titleColor ?? AppColors.text)),
                  if (subtitle != null) Text(subtitle!, style: AppText.small, maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            if (onTap != null) const Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}
