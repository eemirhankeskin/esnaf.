import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'app_registry.dart';

/// Telefonun alt dock çubuğu: Ana Ekran düğmesi + sık kullanılan uygulamalar.
class PhoneDock extends StatelessWidget {
  const PhoneDock({
    super.key,
    required this.activeAppId,
    required this.onOpenApp,
    required this.onHome,
    required this.badges,
  });

  final String? activeAppId;
  final ValueChanged<String> onOpenApp;
  final VoidCallback onHome;
  final Map<String, int> badges;

  @override
  Widget build(BuildContext context) {
    final apps = dockApps;
    return Container(
      height: 74,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(32),
        boxShadow: const [
          BoxShadow(color: Color(0x24506B8F), blurRadius: 30, offset: Offset(0, 12)),
          BoxShadow(color: Color(0x14FFFFFF), blurRadius: 2, offset: Offset(0, -1)),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: _DockItem(
              key: const Key('phone_home_button'),
              label: 'Ana Ekran',
              icon: Icons.home_rounded,
              foreground: activeAppId == null ? AppColors.primary : AppColors.textSecondary,
              background: activeAppId == null ? AppColors.primarySoft : AppColors.surfaceMuted,
              selected: activeAppId == null,
              badge: 0,
              onTap: onHome,
            ),
          ),
          for (final app in apps)
            Expanded(
              child: _DockItem(
                key: Key('dock_app_${app.id}'),
                label: app.title,
                icon: app.icon,
                foreground: app.foreground,
                background: app.background,
                selected: activeAppId == app.id,
                badge: badges[app.id] ?? 0,
                onTap: () => onOpenApp(app.id),
              ),
            ),
        ],
      ),
    );
  }
}

class _DockItem extends StatelessWidget {
  const _DockItem({
    super.key,
    required this.label,
    required this.icon,
    required this.foreground,
    required this.background,
    required this.selected,
    required this.badge,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color foreground;
  final Color background;
  final bool selected;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.circular(13),
                  border: selected ? Border.all(color: foreground, width: 1.6) : null,
                ),
                child: Icon(icon, size: 20, color: foreground),
              ),
              if (badge > 0)
                Positioned(
                  right: -4,
                  top: -4,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.danger,
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: AppColors.surface, width: 1.5),
                    ),
                    child: Text(
                      badge > 9 ? '9+' : '$badge',
                      style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, color: Colors.white, height: 1.0),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected ? AppColors.primary : AppColors.textSecondary,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}
