import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../application/session/game_session.dart';
import '../../core/money.dart';

const _mapSea = Color(0xFFA9D6F5);
const _mapRoadMajor = Color(0xFFF29E4C);
const _mapRoadPrimary = Color(0xFFF6C56F);
const _mapRoadMinor = Color(0xFFFFFFFF);
const _mapBuilding = Color(0xFFD8CDBB);

class _GameBuilding {
  const _GameBuilding({
    required this.id,
    required this.name,
    required this.districtName,
    required this.kind,
    required this.lat,
    required this.lon,
    required this.areaM2,
    required this.priceKurus,
    required this.monthlyRentKurus,
  });
  final String id;
  final String name;
  final String districtName;
  final String kind;
  final double lat;
  final double lon;
  final int areaM2;
  final int priceKurus;
  final int monthlyRentKurus;
}

class _MapProjection {
  _MapProjection(this.bounds, this.size) {
    minLon = (bounds[0] as num).toDouble();
    minLat = (bounds[1] as num).toDouble();
    maxLon = (bounds[2] as num).toDouble();
    maxLat = (bounds[3] as num).toDouble();
    cosLat = math.cos(((minLat + maxLat) / 2) * math.pi / 180);
    xSpan = (maxLon - minLon) * cosLat;
    ySpan = maxLat - minLat;
    scale = math.min(size.width / xSpan, size.height / ySpan);
    offsetX = (size.width - xSpan * scale) / 2;
    offsetY = (size.height - ySpan * scale) / 2;
  }
  final List bounds;
  final Size size;
  late final double minLon, minLat, maxLon, maxLat, cosLat, xSpan, ySpan, scale, offsetX, offsetY;

  Offset project(double lon, double lat) => Offset(
        offsetX + (lon - minLon) * cosLat * scale,
        offsetY + (maxLat - lat) * scale,
      );

  double metersBetween(double lon1, double lat1, double lon2, double lat2) {
    final dLat = (lat2 - lat1) * 111000;
    final dLon = (lon2 - lon1) * 111000 * cosLat;
    return math.sqrt(dLat * dLat + dLon * dLon);
  }
}

class HaritaAppScreen extends StatefulWidget {
  const HaritaAppScreen({super.key, required this.session});

  final GameSession session;

  @override
  State<HaritaAppScreen> createState() => _HaritaAppScreenState();
}

class _HaritaAppScreenState extends State<HaritaAppScreen> {
  final TransformationController _transform = TransformationController();
  Map<String, dynamic>? _map;
  List<_GameBuilding> _buildings = const [];
  _GameBuilding? _selected;
  _GameBuilding? _routeTarget;
  String? _error;
  Size _mapSize = Size.zero;
  double _zoom = 1;

  static const _storeLon = 29.0300;
  static const _storeLat = 40.9900;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rawMap = await rootBundle.loadString('assets/map/istanbul_map.json');
      final rawBuildings = await rootBundle.loadString('assets/data/buildings.json');
      final map = Map<String, dynamic>.from(jsonDecode(rawMap) as Map);
      final bList = ((jsonDecode(rawBuildings) as Map)['buildings'] as List).cast<Map>();
      final buildings = bList.map((b) {
        final m = Map<String, dynamic>.from(b);
        return _GameBuilding(
          id: m['id'] as String,
          name: m['name'] as String,
          districtName: m['districtName'] as String? ?? '',
          kind: m['kind'] as String? ?? 'ev',
          lat: (m['lat'] as num).toDouble(),
          lon: (m['lon'] as num).toDouble(),
          areaM2: (m['areaM2'] as num?)?.round() ?? 0,
          priceKurus: (m['priceKurus'] as num?)?.round() ?? 0,
          monthlyRentKurus: (m['monthlyRentKurus'] as num?)?.round() ?? 0,
        );
      }).toList();
      if (!mounted) return;
      setState(() {
        _map = map;
        _buildings = buildings;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Harita verisi yüklenemedi: $e');
    }
  }

  void _onTapUp(TapUpDetails details) {
    final map = _map;
    if (map == null) return;
    final scene = _transform.toScene(details.localPosition);
    final proj = _MapProjection((map['bounds'] as List), _mapSize);
    _GameBuilding? best;
    var bestDist = 26.0;
    for (final b in _buildings) {
      final p = proj.project(b.lon, b.lat);
      final d = (p - scene).distance;
      if (d < bestDist) {
        bestDist = d;
        best = b;
      }
    }
    if (best != null) {
      setState(() => _selected = best);
      _showBuildingSheet(best);
    }
  }

  Future<void> _showBuildingSheet(_GameBuilding b, {GameSession? liveSession}) async {
    final session = liveSession ?? widget.session;
    final isStore = b.name.contains('Market');
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        key: const Key('map_building_sheet'),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(b.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF1F2A21))),
            const SizedBox(height: 4),
            Text('${b.districtName} · ${_kindLabel(b.kind)} · ${b.areaM2} m²', style: const TextStyle(fontSize: 12, color: Color(0xFF6E7B6E))),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xFFF3F5EA), borderRadius: BorderRadius.circular(14)),
              child: Column(
                children: [
                  _InfoRow(label: 'Satış fiyatı', value: formatMoney(b.priceKurus, whole: true)),
                  if (b.monthlyRentKurus > 0) _InfoRow(label: 'Aylık kira', value: formatMoney(b.monthlyRentKurus, whole: true)),
                  _InfoRow(label: 'Konum', value: '${b.lat.toStringAsFixed(4)}, ${b.lon.toStringAsFixed(4)}'),
                ],
              ),
            ),
            if (isStore) ...[
              const SizedBox(height: 8),
              Text('Bu senin işletmen: ${session.state.store.name}', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF2E7D4F))),
            ],
            const SizedBox(height: 12),
            FilledButton.icon(
              key: const Key('map_go_button'),
              onPressed: () {
                Navigator.of(ctx).pop();
                setState(() => _routeTarget = b);
              },
              icon: const Icon(Icons.directions_walk_rounded, size: 18),
              label: const Text('Buraya Git', style: TextStyle(fontWeight: FontWeight.w800)),
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1C8F7A), foregroundColor: Colors.white, minimumSize: const Size(0, 44)),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => Navigator.of(ctx).pop(),
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
              child: const Text('Kapat'),
            ),
          ],
        ),
      ),
    );
  }

  static String _kindLabel(String kind) {
    switch (kind) {
      case 'ev':
        return 'Ev';
      case 'daire':
        return 'Daire';
      case 'dukkan':
        return 'Dükkân';
      case 'ofis':
        return 'Ofis';
      case 'depo':
        return 'Depo';
      default:
        return kind;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return ColoredBox(color: _mapSea, child: Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)))));
    }
    final map = _map;
    if (map == null) {
      return const ColoredBox(color: _mapSea, child: Center(child: CircularProgressIndicator(color: Colors.white)));
    }
    final projection = _MapProjection((map['bounds'] as List), _mapSize);
    return ColoredBox(
      color: _mapSea,
      child: Stack(
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              _mapSize = Size(constraints.maxWidth, constraints.maxHeight);
              final proj = _MapProjection((map['bounds'] as List), _mapSize);
              return GestureDetector(
                key: const Key('harita_map'),
                onTapUp: _onTapUp,
                child: InteractiveViewer(
                  transformationController: _transform,
                  minScale: 1,
                  maxScale: 5,
                  onInteractionEnd: (_) => setState(() => _zoom = _transform.value.getMaxScaleOnAxis()),
                  child: RepaintBoundary(
                    child: SizedBox(
                      width: constraints.maxWidth,
                      height: constraints.maxHeight,
                      child: CustomPaint(
                        painter: _MapPainter(
                          map: map,
                          projection: proj,
                          buildings: _buildings,
                          selected: _selected,
                          routeTarget: _routeTarget,
                          storeLat: _storeLat,
                          storeLon: _storeLon,
                          zoom: _zoom,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          Positioned(
            left: 10,
            top: 10,
            right: 10,
            child: Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(99)),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.map_rounded, size: 15, color: Color(0xFF1C8F7A)),
                          SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              'İstanbul · 6 pilot ilçe',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF1F2A21)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () => _transform.value = Matrix4.identity(),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(99)),
                    child: const Text('Sıfırla', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF1F2A21))),
                  ),
                ),
              ],
            ),
          ),
          if (_routeTarget != null)
            Positioned(
              left: 12,
              right: 12,
              bottom: 12,
              child: Builder(builder: (context) {
                final b = _routeTarget!;
                final meters = projection.metersBetween(_storeLon, _storeLat, b.lon, b.lat);
                final minutes = math.max(1, (meters / 80).round());
                return Container(
                  key: const Key('map_route_card'),
                  padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 14, offset: Offset(0, 6))]),
                  child: Row(
                    children: [
                      const Icon(Icons.directions_walk_rounded, color: Color(0xFF1C8F7A), size: 22),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${b.name} yolunda', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF1F2A21)), maxLines: 1, overflow: TextOverflow.ellipsis),
                            Text('Yürüyerek ~${(meters / 1000).toStringAsFixed(1)} km · $minutes dk', style: const TextStyle(fontSize: 11, color: Color(0xFF6E7B6E))),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => setState(() => _routeTarget = null),
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
                    ],
                  ),
                );
              }),
            ),
          const Positioned(
            left: 10,
            bottom: 6,
            child: Text('© OpenStreetMap contributors · ODbL', style: TextStyle(fontSize: 8.5, color: Color(0xCC1F2A21))),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 11.5, color: Color(0xFF6E7B6E)))),
          Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF1F2A21))),
        ],
      ),
    );
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter({
    required this.map,
    required this.projection,
    required this.buildings,
    required this.selected,
    required this.routeTarget,
    required this.storeLat,
    required this.storeLon,
    required this.zoom,
  });

  final Map<String, dynamic> map;
  final _MapProjection projection;
  final List<_GameBuilding> buildings;
  final _GameBuilding? selected;
  final _GameBuilding? routeTarget;
  final double storeLat;
  final double storeLon;
  final double zoom;

  @override
  void paint(Canvas canvas, Size size) {
    final proj = projection;
    canvas.drawRect(Offset.zero & size, Paint()..color = _mapSea);

    // District land polygons
    final districtFills = [const Color(0xFFF1ECDD), const Color(0xFFECE6D6), const Color(0xFFF4EFE2)];
    final districts = (map['districts'] as List).cast<Map>();
    for (var di = 0; di < districts.length; di++) {
      final d = districts[di];
      final rings = (d['rings'] as List).cast<List>();
      for (final ring in rings) {
        final path = Path();
        for (var i = 0; i < ring.length; i++) {
          final pt = ring[i] as List;
          final o = proj.project((pt[0] as num).toDouble(), (pt[1] as num).toDouble());
          if (i == 0) {
            path.moveTo(o.dx, o.dy);
          } else {
            path.lineTo(o.dx, o.dy);
          }
        }
        path.close();
        canvas.drawPath(path, Paint()..color = districtFills[di % districtFills.length]);
        canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.4..color = const Color(0xFFBFB49C));
      }
    }

    // Building footprints (colored blocks; pixel/retro look)
    final bPaint = Paint()..color = _mapBuilding;
    final bOutline = Paint()..style = PaintingStyle.stroke..strokeWidth = 0.35..color = const Color(0xFFBDB29E);
    final bList = (map['buildings'] as List).cast<List>();
    for (final b in bList) {
      final lon = (b[0] as num).toDouble();
      final lat = (b[1] as num).toDouble();
      final w = (b[2] as num).toDouble();
      final h = (b[3] as num).toDouble();
      final c = proj.project(lon, lat);
      final wp = w * proj.cosLat * proj.scale;
      final hp = h * proj.scale;
      if (wp < 0.5 || hp < 0.5) continue;
      final rect = Rect.fromCenter(center: c, width: wp, height: hp);
      canvas.drawRect(rect, bPaint);
      if (zoom >= 1.8) canvas.drawRect(rect, bOutline);
    }

    // Roads: residential/minor first, major on top
    final roads = (map['roads'] as List).cast<Map>();
    for (var cls = 4; cls >= 0; cls--) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = switch (cls) { 0 => 4.2, 1 => 3.3, 2 => 2.5, 3 => 1.8, _ => 1.0 }
        ..color = switch (cls) { 0 => _mapRoadMajor, 1 => _mapRoadPrimary, _ => _mapRoadMinor };
      final casing = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = paint.strokeWidth + 1.1
        ..color = cls <= 1 ? const Color(0xFFD58A3B) : const Color(0xFFD9D2C3);
      for (final r in roads) {
        if ((r['c'] as num).round() != cls) continue;
        final pts = (r['p'] as List).cast<List>();
        if (pts.length < 2) continue;
        final path = Path();
        for (var i = 0; i < pts.length; i++) {
          final p = pts[i];
          final o = proj.project((p[0] as num).toDouble(), (p[1] as num).toDouble());
          if (i == 0) {
            path.moveTo(o.dx, o.dy);
          } else {
            path.lineTo(o.dx, o.dy);
          }
        }
        canvas.drawPath(path, casing);
        canvas.drawPath(path, paint);
      }
    }

    // Own store marker
    final storePos = proj.project(storeLon, storeLat);
    canvas.drawCircle(storePos, 7, Paint()..color = const Color(0xFF2F6FED));
    canvas.drawCircle(storePos, 7, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = Colors.white);
    _label(canvas, 'Marketin', storePos + const Offset(9, -6), const Color(0xFF2F6FED));

    // Route line
    if (routeTarget != null) {
      final target = proj.project(routeTarget!.lon, routeTarget!.lat);
      final routePaint = Paint()
        ..color = const Color(0xFF1C8F7A)
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(storePos, target, routePaint);
      canvas.drawCircle(storePos, 5, Paint()..color = const Color(0xFF1C8F7A));
      canvas.drawCircle(target, 6, Paint()..color = const Color(0xFF1C8F7A));
    }

    // Game buildings (purchasable)
    for (final b in buildings) {
      final p = proj.project(b.lon, b.lat);
      final isSelected = selected?.id == b.id;
      final color = switch (b.kind) {
        'ev' || 'daire' => const Color(0xFFE07A3F),
        'dukkan' => const Color(0xFF7A4FD0),
        'ofis' => const Color(0xFF2F6FED),
        'depo' => const Color(0xFF7A7A7A),
        _ => const Color(0xFFE07A3F),
      };
      final r = isSelected ? 7.0 : 5.0;
      canvas.drawCircle(p, r + 2.5, Paint()..color = Colors.white);
      canvas.drawCircle(p, r, Paint()..color = color);
    }
  }

  void _label(Canvas canvas, String text, Offset pos, Color color) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color)),
      textDirection: TextDirection.ltr,
    )..layout();
    final bg = RRect.fromRectAndRadius(Rect.fromLTWH(pos.dx - 4, pos.dy - 2, tp.width + 8, tp.height + 4), const Radius.circular(6));
    canvas.drawRRect(bg, Paint()..color = Colors.white.withValues(alpha: 0.9));
    tp.paint(canvas, pos);
  }

  @override
  bool shouldRepaint(covariant _MapPainter old) =>
      old.selected != selected || old.routeTarget != routeTarget || old.zoom != zoom || old.map != map || old.projection.size != projection.size;
}
