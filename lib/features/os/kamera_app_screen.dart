import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../domain/entities/phone.dart';
import '../shared/soft_widgets.dart';

class _Scene {
  const _Scene(this.id, this.name, this.asset);
  final String id;
  final String name;
  final String asset;
}

const _scenes = <_Scene>[
  _Scene('dukkan', 'Dükkân', 'assets/images/binalar/store_market.png'),
  _Scene('vitrin', 'Vitrin', 'assets/images/binalar/mall_store.png'),
  _Scene('sokak', 'Sokak', 'assets/images/binalar/warehouse.png'),
];

String _assetForScene(String scene) {
  for (final s in _scenes) {
    if (s.id == scene) return s.asset;
  }
  return _scenes.first.asset;
}

/// iOS Kamera benzeri uygulama: sahne seçip dükkân/çevre karesi çeker,
/// fotoğraflar kalıcı galeriye kaydedilir ve oradan silinebilir.
class KameraAppScreen extends ConsumerStatefulWidget {
  const KameraAppScreen({super.key, required this.session});

  final GameSession session;

  @override
  ConsumerState<KameraAppScreen> createState() => _KameraAppScreenState();
}

class _KameraAppScreenState extends ConsumerState<KameraAppScreen> {
  int _scene = 0;
  bool _busy = false;

  Future<void> _shoot() async {
    if (_busy) return;
    setState(() => _busy = true);
    final session = ref.read(gameSessionProvider).valueOrNull ?? widget.session;
    final scene = _scenes[_scene];
    final label = '${scene.name} · ${session.state.store.name} · ${session.clock.shortDateForDayNumber(session.state.day + 1)}';
    final result = await ref.read(gameSessionProvider.notifier).addPhoto(label: label, scene: scene.id);
    if (!mounted) return;
    setState(() => _busy = false);
    showAppSnack(context, result.message, error: !result.ok);
  }

  void _openGallery() {
    showSoftSheet<void>(context: context, builder: (_) => const _GallerySheet());
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull ?? widget.session;
    final photos = session.state.phone.photos;
    final scene = _scenes[_scene];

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
                      scene.asset,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const Icon(Icons.storefront_rounded, color: Colors.white24, size: 80),
                    ),
                  ),
                  CustomPaint(painter: _GridPainter()),
                  Positioned(
                    left: 12,
                    top: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(8)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.circle, color: Colors.redAccent, size: 8),
                          const SizedBox(width: 5),
                          Text('FOTOĞRAF · ${scene.name.toUpperCase()}', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 0.6)),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 10,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < _scenes.length; i++) ...[
                          if (i > 0) const SizedBox(width: 6),
                          GestureDetector(
                            key: Key('camera_scene_${_scenes[i].id}'),
                            onTap: () => setState(() => _scene = i),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                              decoration: BoxDecoration(
                                color: _scene == i ? Colors.white : Colors.black54,
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                _scenes[i].name,
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: _scene == i ? const Color(0xFF111318) : Colors.white70),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(22, 8, 22, 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                GestureDetector(
                  key: const Key('camera_gallery_button'),
                  onTap: _openGallery,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(color: const Color(0xFF23262F), borderRadius: BorderRadius.circular(12)),
                        clipBehavior: Clip.antiAlias,
                        child: photos.isEmpty
                            ? const Icon(Icons.photo_library_outlined, color: Colors.white70, size: 22)
                            : Padding(
                                padding: const EdgeInsets.all(4),
                                child: Image.asset(_assetForScene(photos.first.scene), fit: BoxFit.contain, errorBuilder: (_, _, _) => const Icon(Icons.image_outlined, color: Colors.white54, size: 20)),
                              ),
                      ),
                      if (photos.isNotEmpty)
                        Positioned(
                          right: -5,
                          top: -5,
                          child: Container(
                            constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(color: const Color(0xFF2F6FED), borderRadius: BorderRadius.circular(99), border: Border.all(color: const Color(0xFF0C0D10), width: 1.5)),
                            child: Text('${photos.length}', style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Colors.white)),
                          ),
                        ),
                    ],
                  ),
                ),
                GestureDetector(
                  key: const Key('camera_shutter'),
                  onTap: _busy ? null : _shoot,
                  child: Container(
                    width: 70,
                    height: 70,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: _busy ? Colors.white70 : Colors.white, border: Border.all(color: Colors.black26, width: 4)),
                    child: Center(
                      child: Container(
                        width: 54,
                        height: 54,
                        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 4)]),
                      ),
                    ),
                  ),
                ),
                Container(
                  width: 46,
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: const Color(0xFF23262F), borderRadius: BorderRadius.circular(12)),
                  child: const Text('1x', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Text('Çektiğin kareler galeriye kaydedilir.', style: TextStyle(color: Colors.white38, fontSize: 11)),
          ),
        ],
      ),
    );
  }
}

class _GallerySheet extends ConsumerWidget {
  const _GallerySheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final photos = session.state.phone.photos;
    return SoftSheetBody(
      title: 'Galeri',
      subtitle: photos.isEmpty ? 'Henüz fotoğraf yok.' : '${photos.length} fotoğraf',
      child: photos.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Column(
                  children: [
                    Icon(Icons.photo_library_outlined, size: 38, color: Colors.black26),
                    SizedBox(height: 8),
                    Text('Kamera uygulamasından fotoğraf çekince burada görünür.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.black54)),
                  ],
                ),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final photo in photos) _GalleryTile(photo: photo),
              ],
            ),
    );
  }
}

class _GalleryTile extends ConsumerWidget {
  const _GalleryTile({required this.photo});
  final PhonePhoto photo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      key: Key('photo_item_${photo.id}'),
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(color: const Color(0xFFF4F6FA), borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          Container(
            width: 58,
            height: 50,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(color: const Color(0xFF1A1C22), borderRadius: BorderRadius.circular(9)),
            child: Image.asset(_assetForScene(photo.scene), fit: BoxFit.contain, errorBuilder: (_, _, _) => const Icon(Icons.image_outlined, color: Colors.white38, size: 20)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(photo.label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF14191F)), maxLines: 2, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text('Gün ${photo.day}', style: const TextStyle(fontSize: 10.5, color: Color(0xFF7A8698))),
              ],
            ),
          ),
          IconButton(
            key: Key('delete_photo_${photo.id}'),
            tooltip: 'Fotoğrafı sil',
            onPressed: () async {
              final result = await ref.read(gameSessionProvider.notifier).removePhoto(photo.id);
              if (context.mounted) showAppSnack(context, result.message, error: !result.ok);
            },
            icon: const Icon(Icons.delete_outline_rounded, size: 20, color: Color(0xFFD9565F)),
          ),
        ],
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.16)
      ..strokeWidth = 1;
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
