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
    this.width,
    this.height,
    this.fallbackCircle = true,
  });

  final String assetName;
  final IconData fallbackIcon;
  final double size;
  final double? width;
  final double? height;
  final bool fallbackCircle;

  @override
  Widget build(BuildContext context) {
    final w = width ?? size;
    final h = height ?? size;
    return SizedBox(
      width: w,
      height: h,
      child: Image.asset(
        'assets/images/$assetName',
        fit: BoxFit.contain,
        filterQuality: FilterQuality.none,
        errorBuilder: (_, _, _) => _Fallback(width: w, height: h, icon: fallbackIcon, circle: fallbackCircle),
      ),
    );
  }
}

class _Fallback extends StatelessWidget {
  const _Fallback({required this.width, required this.height, required this.icon, required this.circle});

  final double width;
  final double height;
  final IconData icon;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    final minSide = width < height ? width : height;
    return Container(
      width: width,
      height: height,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.92),
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: circle ? null : BorderRadius.circular(22),
        boxShadow: const [BoxShadow(color: Color(0x22506B8F), blurRadius: 24, offset: Offset(0, 10))],
      ),
      child: Icon(icon, size: minSide * 0.48, color: AppColors.primary),
    );
  }
}
