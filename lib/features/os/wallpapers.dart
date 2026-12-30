import 'package:flutter/material.dart';

enum WallpaperPattern { soft, sunset, ocean, forest, sand, sky }

class WallpaperDef {
  const WallpaperDef({required this.id, required this.name, required this.colors, required this.pattern});
  final String id;
  final String name;
  final List<Color> colors;
  final WallpaperPattern pattern;
}

const wallpapers = <WallpaperDef>[
  WallpaperDef(id: 'lavanta', name: 'Lavanta', colors: [Color(0xFFDDE5F7), Color(0xFFCFD9F2), Color(0xFFE7DDF5)], pattern: WallpaperPattern.soft),
  WallpaperDef(id: 'gunbatimi', name: 'Gün Batımı', colors: [Color(0xFFFFE0C7), Color(0xFFF6C4D6), Color(0xFFD9C2F0)], pattern: WallpaperPattern.sunset),
  WallpaperDef(id: 'okyanus', name: 'Okyanus', colors: [Color(0xFFCDE8F5), Color(0xFFA9D8EA), Color(0xFFD7EEF7)], pattern: WallpaperPattern.ocean),
  WallpaperDef(id: 'orman', name: 'Orman', colors: [Color(0xFFD8EBD5), Color(0xFFB9DDB8), Color(0xFFE4F1DF)], pattern: WallpaperPattern.forest),
  WallpaperDef(id: 'kum', name: 'Kum', colors: [Color(0xFFF5EAD8), Color(0xFFEAD8BF), Color(0xFFF8F1E5)], pattern: WallpaperPattern.sand),
  WallpaperDef(id: 'gok', name: 'Gökyüzü', colors: [Color(0xFFCBE7FF), Color(0xFFE3F2FF), Color(0xFFD6E4FF)], pattern: WallpaperPattern.sky),
];

WallpaperDef wallpaperById(String id) => wallpapers.firstWhere((w) => w.id == id, orElse: () => wallpapers.first);

/// Duvar kâğıdı: gradyan zemin + desene göre yumuşak/pixel şekiller.
class WallpaperView extends StatelessWidget {
  const WallpaperView({super.key, required this.wallpaperId, required this.child});

  final String wallpaperId;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final wallpaper = wallpaperById(wallpaperId);
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: wallpaper.colors),
          ),
        ),
        CustomPaint(painter: _WallpaperPainter(wallpaper.pattern)),
        child,
      ],
    );
  }
}

class _WallpaperPainter extends CustomPainter {
  const _WallpaperPainter(this.pattern);
  final WallpaperPattern pattern;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final white = Paint()..color = Colors.white.withValues(alpha: 0.22);
    final whiteSoft = Paint()..color = Colors.white.withValues(alpha: 0.14);
    final accent = Paint()..color = const Color(0xFF0B6BE1).withValues(alpha: 0.06);

    void circle(Paint paint, double cx, double cy, double r) => canvas.drawCircle(Offset(cx, cy), r, paint);

    switch (pattern) {
      case WallpaperPattern.soft:
        circle(white, w * 0.9, h * 0.12, 120);
        circle(whiteSoft, w * 0.05, h * 0.42, 90);
        circle(accent, w * 0.72, h * 0.72, 150);
      case WallpaperPattern.sunset:
        circle(Paint()..color = const Color(0xFFFFF3D6).withValues(alpha: 0.55), w * 0.74, h * 0.2, 92);
        circle(whiteSoft, w * 0.12, h * 0.55, 130);
        circle(white, w * 0.92, h * 0.78, 110);
      case WallpaperPattern.ocean:
        final p = Path()..moveTo(0, h * 0.62);
        for (var i = 0; i <= 6; i++) {
          final x = w * i / 6;
          p.quadraticBezierTo(x - w / 12, h * 0.58 + (i.isEven ? 18 : -10), x, h * 0.64);
        }
        p.lineTo(w, h);
        p.lineTo(0, h);
        p.close();
        canvas.drawPath(p, whiteSoft);
        circle(white, w * 0.16, h * 0.18, 82);
        circle(whiteSoft, w * 0.86, h * 0.32, 64);
      case WallpaperPattern.forest:
        circle(white, w * 0.18, h * 0.2, 100);
        circle(whiteSoft, w * 0.84, h * 0.48, 130);
        circle(accent, w * 0.4, h * 0.88, 170);
      case WallpaperPattern.sand:
        circle(white, w * 0.78, h * 0.16, 96);
        final p = Path()..moveTo(0, h * 0.7)..quadraticBezierTo(w * 0.35, h * 0.62, w * 0.62, h * 0.72)..quadraticBezierTo(w * 0.85, h * 0.8, w, h * 0.7)..lineTo(w, h)..lineTo(0, h)..close();
        canvas.drawPath(p, whiteSoft);
      case WallpaperPattern.sky:
        // Pixel bulutlar
        void cloud(double x, double y, double s) {
          final rects = [
            [0.0, 0.4, 0.35, 0.6],
            [0.25, 0.1, 0.5, 0.9],
            [0.6, 0.35, 0.4, 0.65],
          ];
          for (final r in rects) {
            canvas.drawRect(Rect.fromLTWH(x + r[0] * s, y + r[1] * s, r[2] * s, r[3] * s), Paint()..color = Colors.white.withValues(alpha: 0.36));
          }
        }

        cloud(w * 0.08, h * 0.12, 120);
        cloud(w * 0.58, h * 0.3, 96);
        cloud(w * 0.12, h * 0.66, 150);
        cloud(w * 0.68, h * 0.82, 110);
    }
  }

  @override
  bool shouldRepaint(covariant _WallpaperPainter oldDelegate) => oldDelegate.pattern != pattern;
}
