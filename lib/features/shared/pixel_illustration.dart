import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Market görselindeki boş tabelanın, kırpılmış görsele göre normalize dikdörtgeni.
/// Dükkân adı bu alanın üzerine yazılır; böylece her dükkân kendi tabelasını taşır.
const Rect kStoreSignRect = Rect.fromLTWH(0.3002, 0.0946, 0.3996, 0.1194);

/// `assets/images/` altındaki pixel-art görseli gösterir; görsel yoksa aynı
/// ölçüde yumuşak bir ikon yedeği kullanır. Pixel görseller bulanıklaşmaması
/// için `FilterQuality.none` ile çizilir. [overlayText] ve [overlayRect]
/// verilirse metin görselin ilgili alanına (ör. market tabelası) yazılır.
class PixelIllustration extends StatefulWidget {
  const PixelIllustration({
    super.key,
    required this.assetName,
    required this.fallbackIcon,
    this.size = 96,
    this.width,
    this.height,
    this.fallbackCircle = true,
    this.overlayText,
    this.overlayRect,
  });

  final String assetName;
  final IconData fallbackIcon;
  final double size;
  final double? width;
  final double? height;
  final bool fallbackCircle;
  final String? overlayText;
  final Rect? overlayRect;

  @override
  State<PixelIllustration> createState() => _PixelIllustrationState();
}

class _PixelIllustrationState extends State<PixelIllustration> {
  bool _failed = false;

  @override
  void didUpdateWidget(covariant PixelIllustration oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.assetName != widget.assetName) _failed = false;
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.width ?? widget.size;
    final h = widget.height ?? widget.size;
    final text = widget.overlayText?.trim();
    final showOverlay = !_failed && text != null && text.isNotEmpty && widget.overlayRect != null;
    return SizedBox(
      width: w,
      height: h,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'assets/images/${widget.assetName}',
            fit: BoxFit.contain,
            filterQuality: FilterQuality.none,
            errorBuilder: (_, _, _) {
              if (!_failed) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && !_failed) setState(() => _failed = true);
                });
              }
              return _Fallback(width: w, height: h, icon: widget.fallbackIcon, circle: widget.fallbackCircle);
            },
          ),
          if (showOverlay)
            Positioned(
              left: widget.overlayRect!.left * w,
              top: widget.overlayRect!.top * h,
              width: widget.overlayRect!.width * w,
              height: widget.overlayRect!.height * h,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    text,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: h * 0.125,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      height: 1.0,
                      letterSpacing: h * 0.002,
                      shadows: const [Shadow(color: Color(0x66000000), offset: Offset(0, 1))],
                    ),
                  ),
                ),
              ),
            ),
        ],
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
