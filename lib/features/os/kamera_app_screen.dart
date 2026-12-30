import 'package:flutter/material.dart';

import '../../application/session/game_session.dart';
import '../shared/soft_widgets.dart';

/// iOS Kamera benzeri uygulama: dükkân görünümünü çerçeveye alıp fotoğraf çekme (ilk sürüm).
class KameraAppScreen extends StatefulWidget {
  const KameraAppScreen({super.key, required this.session});

  final GameSession session;

  @override
  State<KameraAppScreen> createState() => _KameraAppScreenState();
}

class _KameraAppScreenState extends State<KameraAppScreen> {
  int _count = 0;
  String? _lastLabel;

  void _shoot() {
    final s = widget.session;
    final label = '${s.state.store.name} · ${s.clock.shortDateForDayNumber(s.state.day + 1)}';
    setState(() {
      _count += 1;
      _lastLabel = label;
    });
    showAppSnack(context, 'Fotoğraf çekildi ($_count)');
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF0C0D10),
      child: Column(
        children: [
          Expanded(
            child: Container(
              margin: const EdgeInsets.fromLTRB(14, 14, 14, 8),
              decoration: BoxDecoration(color: const Color(0xFF1A1C22), borderRadius: BorderRadius.circular(18), border: Border.all(color: Colors.white12)),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Center(
                    child: Image.asset(
                      'assets/images/binalar/store_market.png',
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const Icon(Icons.storefront_rounded, color: Colors.white24, size: 80),
                    ),
                  ),
                  // Kadraj ızgarası
                  CustomPaint(painter: _GridPainter()),
                  Positioned(
                    left: 12,
                    top: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(8)),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.circle, color: Colors.redAccent, size: 8),
                          SizedBox(width: 5),
                          Text('FOTOĞRAF', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 0.6)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_count > 0)
            SizedBox(
              height: 58,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                itemCount: _count,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) => Container(
                  width: 46,
                  height: 46,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(color: const Color(0xFF23262F), borderRadius: BorderRadius.circular(10), border: index == 0 ? Border.all(color: Colors.white, width: 1.5) : null),
                  child: Image.asset('assets/images/binalar/store_market.png', fit: BoxFit.contain, errorBuilder: (_, _, _) => const Icon(Icons.image_outlined, color: Colors.white24, size: 20)),
                ),
              ),
            ),
          Container(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(width: 46, height: 46, decoration: BoxDecoration(color: const Color(0xFF23262F), borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.photo_library_outlined, color: Colors.white70, size: 22)),
                GestureDetector(
                  key: const Key('camera_shutter'),
                  onTap: _shoot,
                  child: Container(
                    width: 70,
                    height: 70,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white, border: Border.all(color: Colors.black26, width: 4)),
                    child: Center(child: Container(width: 54, height: 54, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 4)]))),
                  ),
                ),
                Container(width: 46, height: 46, alignment: Alignment.center, decoration: BoxDecoration(color: const Color(0xFF23262F), borderRadius: BorderRadius.circular(12)), child: const Text('1x', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12))),
              ],
            ),
          ),
          if (_lastLabel != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text('Son kare: $_lastLabel', style: const TextStyle(color: Colors.white54, fontSize: 11))),
        ],
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.16)..strokeWidth = 1;
    for (var i = 1; i < 3; i++) {
      final x = size.width * i / 3;
      final y = size.height * i / 3;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
