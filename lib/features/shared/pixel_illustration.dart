import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// `assets/images/` altındaki pixel-art görseli gösterir; görsel henüz yoksa
/// aynı ölçüde yumuşak bir ikon yedeği kullanır. Pixel görseller bulanıklaşmaması
/// için `FilterQuality.none` ile çizilir.
class PixelIllustration extends StatelessWidget {
  const PixelIllustration({
    super.key,
    required this.assetName,
    required this.fallbackIcon,
    this.size = 96,
    this.fallbackCircle = true,
  });

  final String assetName;
  final IconData fallbackIcon;
  final double size;
  final bool fallbackCircle;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Image.asset(
        'assets/images/$assetName',
        fit: BoxFit.contain,
        filterQuality: FilterQuality.none,
        errorBuilder: (_, _, _) => _Fallback(size: size, icon: fallbackIcon, circle: fallbackCircle),
      ),
    );
  }
}

class _Fallback extends StatelessWidget {
  const _Fallback({required this.size, required this.icon, required this.circle});

  final double size;
  final IconData icon;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: circle
          ? BoxDecoration(
              color: AppColors.surface.withValues(alpha: 0.92),
              shape: BoxShape.circle,
              boxShadow: const [BoxShadow(color: Color(0x22506B8F), blurRadius: 24, offset: Offset(0, 10))],
            )
          : null,
      child: Icon(icon, size: size * 0.48, color: AppColors.primary),
    );
  }
}
