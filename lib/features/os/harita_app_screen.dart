import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../core/game_clock.dart';
import '../../core/money.dart';
import '../../domain/commands/food_commands.dart';
import '../../domain/commands/map_commands.dart';
import '../../domain/content/content_models.dart';
import '../../domain/entities/world_map.dart';
import '../../domain/map/map_travel.dart';
import '../../domain/map/poi_hours.dart';
import '../../domain/map/route_graph.dart';
import '../shared/soft_widgets.dart';
import 'os_router.dart';

const _mapSea = Color(0xFFA9D6F5);
const _mapRoadMajor = Color(0xFFF29E4C);
const _mapRoadPrimary = Color(0xFFF6C56F);
const _mapRoadMinor = Color(0xFFFFFFFF);
const _mapBuilding = Color(0xFFD8CDBB);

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

class _MapPoi {
  const _MapPoi({
    required this.id,
    required this.name,
    required this.category,
    required this.lon,
    required this.lat,
  });

  final String id;
  final String name;
  final String category;
  final double lon;
  final double lat;
}

class _PlaceTarget {
  const _PlaceTarget({
    required this.id,
    required this.name,
    required this.lat,
    required this.lon,
    required this.isBuilding,
  });

  final String id;
  final String name;
  final double lat;
  final double lon;
  final bool isBuilding;
}

Color _poiColor(String category) {
  switch (category) {
    case 'metro':
      return const Color(0xFF2F6FED);
    case 'bus':
      return const Color(0xFFE07A3F);
    case 'ferry':
      return const Color(0xFF1C8F7A);
    case 'park':
      return const Color(0xFF3FA35A);
    case 'bank':
      return const Color(0xFF7A4FD0);
    case 'food':
      return const Color(0xFFD9534F);
    case 'market':
      return const Color(0xFFE0A100);
    case 'pharmacy':
      return const Color(0xFF2BB24C);
    case 'fuel':
      return const Color(0xFF555555);
    case 'taxi':
      return const Color(0xFFF1C232);
    case 'industry':
      return const Color(0xFF8A6A4F);
    case 'avm':
      return const Color(0xFFB85A16);
    default:
      return const Color(0xFF6E7B6E);
  }
}

const List<_MapPoi> _syntheticPois = [
  _MapPoi(id: 'avm_akasya', name: 'Akasya AVM', category: 'avm', lon: 29.0355, lat: 41.0030),
  _MapPoi(id: 'avm_palladium', name: 'Palladium AVM', category: 'avm', lon: 29.1180, lat: 40.9960),
  _MapPoi(id: 'avm_cevahir', name: 'Cevahir AVM', category: 'avm', lon: 28.9925, lat: 41.0625),
  _MapPoi(id: 'avm_kanyon', name: 'Kanyon AVM', category: 'avm', lon: 29.0090, lat: 41.0780),
  _MapPoi(id: 'avm_historia', name: 'Historia AVM', category: 'avm', lon: 28.9270, lat: 41.0160),
  _MapPoi(id: 'avm_nautilus', name: 'Tepe Nautilus AVM', category: 'avm', lon: 29.0380, lat: 40.9950),
  _MapPoi(id: 'taxi_kadikoy', name: 'Kadıköy Taksi Durağı', category: 'taxi', lon: 29.0265, lat: 40.9905),
  _MapPoi(id: 'taxi_uskudar', name: 'Üsküdar Taksi Durağı', category: 'taxi', lon: 29.0152, lat: 41.0255),
  _MapPoi(id: 'taxi_besiktas', name: 'Beşiktaş Taksi Durağı', category: 'taxi', lon: 29.0075, lat: 41.0428),
  _MapPoi(id: 'taxi_sisli', name: 'Şişli Taksi Durağı', category: 'taxi', lon: 28.9870, lat: 41.0602),
  _MapPoi(id: 'taxi_fatih', name: 'Fatih Taksi Durağı', category: 'taxi', lon: 28.9495, lat: 41.0186),
  _MapPoi(id: 'taxi_atasehir', name: 'Ataşehir Taksi Durağı', category: 'taxi', lon: 29.1240, lat: 40.9923),
  _MapPoi(id: 'industry_kadikoy', name: 'Kadıköy Sanayi Sitesi', category: 'industry', lon: 29.0500, lat: 40.9990),
  _MapPoi(id: 'industry_atasehir', name: 'Ataşehir Sanayi Sitesi', category: 'industry', lon: 29.1350, lat: 40.9980),
  _MapPoi(id: 'industry_sisli', name: 'Şişli Sanayi Sitesi', category: 'industry', lon: 28.9850, lat: 41.0720),
];

String _poiLabel(String category) {
  switch (category) {
    case 'metro':
      return 'Metro durağı';
    case 'bus':
      return 'Otobüs durağı';
    case 'ferry':
      return 'Vapur iskelesi';
    case 'park':
      return 'Park';
    case 'bank':
      return 'Banka';
    case 'food':
      return 'Kafe / restoran';
    case 'market':
      return 'Market';
    case 'pharmacy':
      return 'Eczane';
    case 'fuel':
      return 'Akaryakıt';
    case 'shop':
      return 'Dükkân';
    case 'taxi':
      return 'Taksi durağı';
    case 'industry':
      return 'Sanayi sitesi';
    case 'avm':
      return 'Alışveriş merkezi';
    default:
      return 'Yer';
  }
}

class HaritaAppScreen extends ConsumerStatefulWidget {
  const HaritaAppScreen({super.key, required this.session});

  final GameSession session;

  @override
  ConsumerState<HaritaAppScreen> createState() => _HaritaAppScreenState();
}

class _HaritaAppScreenState extends ConsumerState<HaritaAppScreen> {
  final TransformationController _transform = TransformationController();
  Map<String, dynamic>? _map;
  RouteGraph? _routeGraph;
  RoutePath? _route;
  List<_MapPoi> _pois = const [];
  BuildingDef? _selected;
  _MapPoi? _selectedPoi;
  _PlaceTarget? _routeTarget;
  String _travelMode = 'walk';
  String _paymentMethod = MapCommands.payCash;
  String? _transitBoard;
  String? _transitAlight;
  String? _activePathKey;
  RoutePath? _activePathCache;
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
      final map = Map<String, dynamic>.from(jsonDecode(rawMap) as Map);
      final pois = <_MapPoi>[];
      final rawPois = (map['pois'] as List?) ?? const [];
      for (var i = 0; i < rawPois.length; i++) {
        final p = rawPois[i];
        if (p is! List || p.length < 4) continue;
        pois.add(_MapPoi(
          id: 'poi_$i',
          lon: (p[0] as num).toDouble(),
          lat: (p[1] as num).toDouble(),
          category: '${p[2]}',
          name: '${p[3]}',
        ));
      }
      pois.addAll(_syntheticPois);
      if (!mounted) return;
      setState(() {
        _map = map;
        _pois = pois;
      });
      // Rota grafiği haritadan sonra arka planda yüklenir.
      try {
        final rawGraph = await rootBundle.loadString('assets/map/route_graph.json');
        final graph = RouteGraph.fromJson(Map<String, dynamic>.from(jsonDecode(rawGraph) as Map));
        if (mounted) setState(() => _routeGraph = graph);
      } catch (_) {
        // Rota grafiği yoksa rota düz çizgi olarak gösterilir.
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Harita verisi yüklenemedi: $e');
    }
  }

  _MapPoi? _nearestTransit(double lat, double lon) {
    _MapPoi? best;
    var bestD = double.infinity;
    final cosLat = math.cos(lat * math.pi / 180);
    for (final p in _pois) {
      if (p.category != 'metro' && p.category != 'ferry' && p.category != 'bus') continue;
      final dx = (p.lon - lon) * cosLat;
      final dy = p.lat - lat;
      final d = dx * dx + dy * dy;
      if (d < bestD) {
        bestD = d;
        best = p;
      }
    }
    return best;
  }

  String _transitLineLabel(_MapPoi p) {
    switch (p.category) {
      case 'metro':
        return 'Metro';
      case 'ferry':
        return 'Vapur';
      default:
        return 'Metrobüs / İETT';
    }
  }

  void _setRoute(_PlaceTarget target) {
    final session = ref.read(gameSessionProvider).valueOrNull ?? widget.session;
    final wm = session.state.worldMap;
    final board = _nearestTransit(wm.lat, wm.lon);
    final alight = _nearestTransit(target.lat, target.lon);
    setState(() {
      _routeTarget = target;
      _selectedPoi = null;
      _travelMode = 'walk';
      _paymentMethod = MapCommands.payCash;
      _transitBoard = board == null ? null : '${board.name} (${_transitLineLabel(board)})';
      _transitAlight = alight == null ? null : '${alight.name} (${_transitLineLabel(alight)})';
      _route = _routeGraph?.findRoute(
        fromLon: wm.lon,
        fromLat: wm.lat,
        toLon: target.lon,
        toLat: target.lat,
      );
    });
  }

  RoutePath? _activePathFor(MapRouteState route) {
    final key = '${route.targetId}:${route.startGameMinutes}';
    if (_activePathKey == key) return _activePathCache;
    final path = _routeGraph?.findRoute(
      fromLon: route.fromLon,
      fromLat: route.fromLat,
      toLon: route.targetLon,
      toLat: route.targetLat,
    );
    _activePathKey = key;
    _activePathCache = path;
    return path;
  }

  /// Rotanın [progress] (0–1) oranındaki konumunu döndürür.
  (double, double) _pointAlongRoute(MapRouteState route, RoutePath path, double progress) {
    final pts = <(double, double)>[
      (route.fromLat, route.fromLon),
      for (final p in path.points) (p.lat, p.lon),
      (route.targetLat, route.targetLon),
    ];
    if (pts.length < 2) return (route.fromLat, route.fromLon);
    double dist((double, double) a, (double, double) b) {
      final mid = (a.$1 + b.$1) * 0.5 * math.pi / 180;
      final dy = (b.$1 - a.$1) * 111000.0;
      final dx = (b.$2 - a.$2) * 111000.0 * math.cos(mid);
      return math.sqrt(dx * dx + dy * dy);
    }

    var total = 0.0;
    for (var i = 1; i < pts.length; i++) {
      total += dist(pts[i - 1], pts[i]);
    }
    if (total <= 0) return (route.targetLat, route.targetLon);
    var remaining = total * progress.clamp(0.0, 1.0);
    for (var i = 1; i < pts.length; i++) {
      final seg = dist(pts[i - 1], pts[i]);
      if (remaining <= seg && seg > 0) {
        final t = remaining / seg;
        final lat = pts[i - 1].$1 + (pts[i].$1 - pts[i - 1].$1) * t;
        final lon = pts[i - 1].$2 + (pts[i].$2 - pts[i - 1].$2) * t;
        return (lat, lon);
      }
      remaining -= seg;
    }
    return (route.targetLat, route.targetLon);
  }

  void _selectBuildingRoute(BuildingDef b) => _setRoute(
        _PlaceTarget(id: b.id, name: b.name, lat: b.lat, lon: b.lon, isBuilding: true),
      );

  void _onTapUp(TapUpDetails details) {
    final map = _map;
    if (map == null) return;
    final session = ref.read(gameSessionProvider).valueOrNull ?? widget.session;
    final scene = _transform.toScene(details.localPosition);
    final proj = _MapProjection((map['bounds'] as List), _mapSize);
    final storePos = proj.project(_storeLon, _storeLat);
    if ((storePos - scene).distance <= 22) {
      _showOwnStoreSheet();
      return;
    }
    BuildingDef? best;
    var bestDist = 26.0;
    for (final b in session.content.buildings) {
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
      return;
    }
    _MapPoi? bestPoi;
    var bestPoiDist = 18.0;
    for (final poi in _pois) {
      final p = proj.project(poi.lon, poi.lat);
      final d = (p - scene).distance;
      if (d < bestPoiDist) {
        bestPoiDist = d;
        bestPoi = poi;
      }
    }
    if (bestPoi != null) {
      setState(() => _selectedPoi = bestPoi);
      _showPoiSheet(bestPoi);
    }
  }

  Future<void> _showPoiSheet(_MapPoi poi) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final session = ref.watch(gameSessionProvider).valueOrNull ?? widget.session;
        final discovered = session.state.worldMap.discoveredPlaceIds.contains(poi.id);
        final clock = session.clock;
        final date = clock.dateForUpcoming(session.state.time.dayIndex);
        final isOpen = PoiHours.isOpen(
          category: poi.category,
          weekDay: clock.weekdayIndex(date),
          minuteOfDay: session.state.time.minuteOfDay,
        );
        return Container(
          key: const Key('map_poi_sheet'),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(color: _poiColor(poi.category), shape: BoxShape.circle),
                    child: const Icon(Icons.place_rounded, size: 18, color: Colors.white),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(poi.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Color(0xFF1F2A21))),
                        Text(
                          '${_poiLabel(poi.category)} · ${discovered ? 'Keşfedildi' : 'Henüz keşfedilmedi'} · ${isOpen ? 'Açık' : 'Kapalı'}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: isOpen ? const Color(0xFF1C8F62) : const Color(0xFFC0453A),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: const Color(0xFFF3F5EA), borderRadius: BorderRadius.circular(14)),
                child: Column(
                  children: [
                    _InfoRow(label: 'Tür', value: _poiLabel(poi.category)),
                    _InfoRow(label: 'Durum', value: '${isOpen ? 'Açık' : 'Kapalı'} · ${PoiHours.hoursLabel(poi.category)}'),
                    _InfoRow(label: 'Konum', value: '${poi.lat.toStringAsFixed(4)}, ${poi.lon.toStringAsFixed(4)}'),
                    if (poi.category == 'metro' || poi.category == 'bus' || poi.category == 'ferry')
                      const _InfoRow(label: 'Toplu taşıma', value: 'Tek biniş · İstanbulkart'),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      key: const Key('poi_go_button'),
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        _setRoute(_PlaceTarget(id: poi.id, name: poi.name, lat: poi.lat, lon: poi.lon, isBuilding: false));
                      },
                      icon: const Icon(Icons.directions_walk_rounded, size: 17),
                      label: const Text('Buraya Git', style: TextStyle(fontWeight: FontWeight.w800)),
                      style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1C8F7A), foregroundColor: Colors.white, minimumSize: const Size(0, 42)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('poi_enter_button'),
                      onPressed: isOpen
                          ? () {
                              Navigator.of(ctx).pop();
                              _enterPoi(poi);
                            }
                          : null,
                      icon: const Icon(Icons.login_rounded, size: 17),
                      label: Text(isOpen ? 'İçeri Gir' : 'Şu an kapalı', style: const TextStyle(fontWeight: FontWeight.w800)),
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 42)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  void _enterPoi(_MapPoi poi) {
    if (poi.category == 'bank') {
      OsRouter.openApp('bank_tarim');
      return;
    }
    if (poi.category == 'food') {
      _showFoodInterior(poi);
      return;
    }
    if (poi.category == 'market') {
      _showMarketInterior(poi);
      return;
    }
    if (poi.category == 'avm') {
      _showAvmInterior(poi);
      return;
    }
    if (poi.category == 'taxi') {
      showAppSnack(context, '${poi.name}: Bir hedefe “Buraya Git” deyip Taksi modunu seçebilirsin.');
      return;
    }
    if (poi.category == 'industry') {
      _showIndustryInterior(poi);
      return;
    }
    showAppSnack(context, '${poi.name}: ${_poiLabel(poi.category)} iç mekânı yakında hazır olacak.');
  }

  Future<void> _showIndustryInterior(_MapPoi poi) async {
    const workshops = [
      ('Oto tamir atölyesi', 'Bakım ve onarım için Garaj’ı kullanabilirsin.'),
      ('Matbaa ve ambalaj', 'Etiket, koli ve poşet tedariki.'),
      ('Toptancı deposu', 'Mağazan için toplu ürün tedariki.'),
    ];
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        key: const Key('map_industry_sheet'),
        decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(poi.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF1F2A21))),
            const SizedBox(height: 4),
            const Text('Sanayi sitesi · Atölyeler ve toptancılar', style: TextStyle(fontSize: 11.5, color: Color(0xFF6E7B6E))),
            const SizedBox(height: 10),
            for (final w in workshops)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.build_rounded, size: 16, color: Color(0xFF8A6A4F)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(w.$1, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF1F2A21))),
                          Text(w.$2, style: const TextStyle(fontSize: 11, color: Color(0xFF6E7B6E))),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            FilledButton.icon(
              key: const Key('industry_supplier_button'),
              onPressed: () {
                Navigator.of(ctx).pop();
                OsRouter.openApp('market');
              },
              icon: const Icon(Icons.local_shipping_rounded, size: 18),
              label: const Text('Tedarik siparişlerini aç', style: TextStyle(fontWeight: FontWeight.w800)),
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF8A6A4F), foregroundColor: Colors.white, minimumSize: const Size(0, 44)),
            ),
            const SizedBox(height: 6),
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Kapat')),
          ],
        ),
      ),
    );
  }

  Future<void> _showAvmInterior(_MapPoi poi) async {
    const stores = ['Giyim mağazaları', 'Elektronik reyonu', 'Market ve yiyecek katı', 'Sinema ve kafe'];
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        key: const Key('map_avm_sheet'),
        decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(poi.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF1F2A21))),
            const SizedBox(height: 4),
            const Text('Alışveriş merkezi · Mağazalar ve yiyecek katı', style: TextStyle(fontSize: 11.5, color: Color(0xFF6E7B6E))),
            const SizedBox(height: 10),
            for (final store in stores)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    const Icon(Icons.storefront_rounded, size: 15, color: Color(0xFFB85A16)),
                    const SizedBox(width: 8),
                    Text(store, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF1F2A21))),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            FilledButton.icon(
              key: const Key('avm_market_button'),
              onPressed: () {
                Navigator.of(ctx).pop();
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _showMarketInterior(poi);
                });
              },
              icon: const Icon(Icons.shopping_basket_rounded, size: 18),
              label: const Text('Market katına git', style: TextStyle(fontWeight: FontWeight.w800)),
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB85A16), foregroundColor: Colors.white, minimumSize: const Size(0, 44)),
            ),
            const SizedBox(height: 4),
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Kapat')),
          ],
        ),
      ),
    );
  }

  Future<void> _showOwnStoreSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final session = ref.watch(gameSessionProvider).valueOrNull ?? widget.session;
        return Container(
          key: const Key('map_store_sheet'),
          decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(session.state.store.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF1F2A21))),
              const SizedBox(height: 4),
              const Text('Kendi marketin · İçeri girip stok, fiyat ve siparişleri yönetebilirsin.', style: TextStyle(fontSize: 12, color: Color(0xFF6E7B6E))),
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const Key('map_enter_store_button'),
                onPressed: () {
                  Navigator.of(ctx).pop();
                  OsRouter.openApp('market');
                },
                icon: const Icon(Icons.storefront_rounded, size: 18),
                label: const Text('Market içine gir', style: TextStyle(fontWeight: FontWeight.w800)),
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2F6FED), foregroundColor: Colors.white, minimumSize: const Size(0, 44)),
              ),
              const SizedBox(height: 8),
              TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Kapat')),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showFoodInterior(_MapPoi poi) async {
    final items = FoodCommands.menuForPoi(poi.id);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        key: const Key('map_food_sheet'),
        decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(poi.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF1F2A21))),
            const SizedBox(height: 4),
            const Text('Menü · Sipariş ~15 dk içinde hazır olur (60× eylem)', style: TextStyle(fontSize: 11.5, color: Color(0xFF6E7B6E))),
            const SizedBox(height: 10),
            for (final item in items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(child: Text(item.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF1F2A21)))),
                    Text(formatMoney(item.priceKurus, whole: true), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF4B5B4E))),
                    const SizedBox(width: 8),
                    FilledButton(
                      key: Key('food_order_${item.id}'),
                      onPressed: () async {
                        Navigator.of(ctx).pop();
                        final result = await ref.read(gameSessionProvider.notifier).orderFood(
                              poiId: poi.id,
                              poiName: poi.name,
                              itemId: item.id,
                            );
                        if (!mounted) return;
                        showAppSnack(context, result.message, error: !result.ok);
                      },
                      style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD9534F), foregroundColor: Colors.white, minimumSize: const Size(0, 32), padding: const EdgeInsets.symmetric(horizontal: 12)),
                      child: const Text('Sipariş', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 6),
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Kapat')),
          ],
        ),
      ),
    );
  }

  Future<void> _showMarketInterior(_MapPoi poi) async {
    const items = FoodCommands.groceryItems;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        key: const Key('map_market_sheet'),
        decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(poi.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF1F2A21))),
            const SizedBox(height: 4),
            const Text('Market · Ev ihtiyaçları', style: TextStyle(fontSize: 11.5, color: Color(0xFF6E7B6E))),
            const SizedBox(height: 10),
            for (final item in items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(child: Text(item.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF1F2A21)))),
                    Text(formatMoney(item.priceKurus, whole: true), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF4B5B4E))),
                    const SizedBox(width: 8),
                    FilledButton(
                      key: Key('market_buy_${item.id}'),
                      onPressed: () async {
                        Navigator.of(ctx).pop();
                        final result = await ref.read(gameSessionProvider.notifier).buyGrocery(
                              poiName: poi.name,
                              itemId: item.id,
                            );
                        if (!mounted) return;
                        showAppSnack(context, result.message, error: !result.ok);
                      },
                      style: FilledButton.styleFrom(backgroundColor: const Color(0xFFE0A100), foregroundColor: Colors.white, minimumSize: const Size(0, 32), padding: const EdgeInsets.symmetric(horizontal: 12)),
                      child: const Text('Satın Al', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 6),
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Kapat')),
          ],
        ),
      ),
    );
  }

  Future<void> _showInteriorForBuilding(BuildingDef b) async {
    final isHome = b.kind == 'ev' || b.kind == 'daire';
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        key: const Key('map_interior_sheet'),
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
            Text(
              isHome
                  ? 'Evine girdin. Burada dinlenebilir veya sabaha kadar uyuyabilirsin.'
                  : 'Bina senin. İçeriden şirketini ve işletmeni yönetebilirsin.',
              style: const TextStyle(fontSize: 12, color: Color(0xFF6E7B6E)),
            ),
            const SizedBox(height: 14),
            if (!isHome) ...[
              FilledButton.icon(
                key: const Key('interior_company_button'),
                onPressed: () {
                  Navigator.of(ctx).pop();
                  OsRouter.openApp('company');
                },
                icon: const Icon(Icons.business_center_rounded, size: 18),
                label: const Text('Şirketim’i Aç', style: TextStyle(fontWeight: FontWeight.w800)),
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2F6FED), foregroundColor: Colors.white, minimumSize: const Size(0, 44)),
              ),
              const SizedBox(height: 8),
            ],
            if (isHome) ...[
              FilledButton.icon(
                key: const Key('interior_rest_button'),
                onPressed: () async {
                  final result = await ref.read(gameSessionProvider.notifier).restAtHome();
                  if (ctx.mounted) Navigator.of(ctx).pop();
                  if (!mounted) return;
                  showAppSnack(context, result.message, error: !result.ok);
                },
                icon: const Icon(Icons.weekend_outlined, size: 18),
                label: const Text('Evde dinlen · 1 blok', style: TextStyle(fontWeight: FontWeight.w800)),
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1C8F7A), foregroundColor: Colors.white, minimumSize: const Size(0, 44)),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('interior_sleep_button'),
                onPressed: () async {
                  final result = await ref.read(gameSessionProvider.notifier).startSleep();
                  if (ctx.mounted) Navigator.of(ctx).pop();
                  if (!mounted) return;
                  showAppSnack(context, result.message, error: !result.ok);
                },
                icon: const Icon(Icons.bedtime_outlined, size: 18),
                label: const Text('Uyu · sabaha kadar (07:00)', style: TextStyle(fontWeight: FontWeight.w800)),
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
              ),
            ],
            const SizedBox(height: 8),
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Kapat')),
          ],
        ),
      ),
    );
  }

  Future<void> _showBuildingSheet(BuildingDef b) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final session = ref.watch(gameSessionProvider).valueOrNull ?? widget.session;
        final owned = session.state.worldMap.owns(b.id);
        return Container(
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
              if (owned) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(color: const Color(0xFFE3F4E8), borderRadius: BorderRadius.circular(12)),
                  child: const Row(
                    children: [
                      Icon(Icons.verified_rounded, size: 17, color: Color(0xFF1C8F62)),
                      SizedBox(width: 6),
                      Text('Bu bina senin', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF1C8F62))),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  key: const Key('map_enter_button'),
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    _showInteriorForBuilding(b);
                  },
                  icon: const Icon(Icons.login_rounded, size: 18),
                  label: const Text('İçeri Gir', style: TextStyle(fontWeight: FontWeight.w800)),
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2F6FED), foregroundColor: Colors.white, minimumSize: const Size(0, 42)),
                ),
              ] else ...[
                const SizedBox(height: 10),
                FilledButton.icon(
                  key: const Key('map_buy_button'),
                  onPressed: () async {
                    final result = await ref.read(gameSessionProvider.notifier).buyBuilding(b.id);
                    if (ctx.mounted) Navigator.of(ctx).pop();
                    if (!mounted) return;
                    showAppSnack(context, result.message, error: !result.ok);
                  },
                  icon: const Icon(Icons.shopping_cart_checkout_rounded, size: 18),
                  label: Text('Satın Al · ${formatMoney(b.priceKurus, whole: true)}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB85A16), foregroundColor: Colors.white, minimumSize: const Size(0, 44)),
                ),
              ],
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const Key('map_go_button'),
                onPressed: () {
                  Navigator.of(ctx).pop();
                  _selectBuildingRoute(b);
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
        );
      },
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
    final session = ref.watch(gameSessionProvider).valueOrNull ?? widget.session;
    final time = session.state.time;
    final wm = session.state.worldMap;
    final inAction = time.isAction;
    final actionSpeed = time.timeMode == 'normal' ? 1 : 60;
    final activeRoute = wm.activeRoute;
    final activePath = activeRoute != null ? _activePathFor(activeRoute) : null;
    var displayLat = wm.lat;
    var displayLon = wm.lon;
    if (activeRoute != null && activePath != null && time.activeActionId?.startsWith('travel:') == true) {
      final totalSeconds = activeRoute.durationMinutes * 60;
      if (totalSeconds > 0) {
        final progress = 1 - time.actionRemainingGameSeconds / totalSeconds;
        final pos = _pointAlongRoute(activeRoute, activePath, progress);
        displayLat = pos.$1;
        displayLon = pos.$2;
      }
    }
    final painterTarget = _routeTarget ??
        (activeRoute != null
            ? _PlaceTarget(
                id: activeRoute.targetId,
                name: activeRoute.targetName,
                lat: activeRoute.targetLat,
                lon: activeRoute.targetLon,
                isBuilding: !activeRoute.isPoi,
              )
            : null);
    final painterRoute = _route ?? activePath;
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
                          buildings: session.content.buildings,
                          pois: _pois,
                          selected: _selected,
                          selectedPoi: _selectedPoi,
                          routeTarget: painterTarget,
                          route: painterRoute,
                          storeLat: _storeLat,
                          storeLon: _storeLon,
                          playerLat: displayLat,
                          playerLon: displayLon,
                          ownedIds: session.state.worldMap.ownedBuildingIds.toSet(),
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
                final wm = session.state.worldMap;
                final quote = MapTravelMath.quote(_travelMode, wm.lat, wm.lon, b.lat, b.lon);
                final paymentMode = _travelMode == 'walk' ? MapCommands.payCash : _paymentMethod;
                final cost = quote.costForPayment(paymentMode);
                final activeCards = session.state.banking.cards.where((c) => c.isActive).toList();
                final detail = _travelMode == 'taxi'
                    ? 'Taksi ${quote.waitMinutes} dk geliş · ~${quote.minutes} dk'
                    : _travelMode == 'transit'
                        ? '${quote.transfers} aktarma · ~${quote.minutes} dk'
                        : '~${quote.minutes} dk';
                return Container(
                  key: const Key('map_route_card'),
                  padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 14, offset: Offset(0, 6))]),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.navigation_rounded, color: Color(0xFF1C8F7A), size: 20),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              inAction ? '${b.name} yolunda · kalan ${time.remainingActionMinutes} dk' : '${b.name} yolunda',
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF1F2A21)),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          IconButton(
                            onPressed: () => setState(() {
                              _routeTarget = null;
                              _route = null;
                            }),
                            icon: const Icon(Icons.close_rounded, size: 18),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          for (final m in const [('walk', 'Yürü'), ('transit', 'Toplu Taşıma'), ('taxi', 'Taksi')])
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(right: 4),
                                child: GestureDetector(
                                  key: Key('map_mode_${m.$1}'),
                                  onTap: inAction
                                      ? null
                                      : () => setState(() {
                                            _travelMode = m.$1;
                                            _paymentMethod = m.$1 == 'transit'
                                                ? MapCommands.payTransitCard
                                                : MapCommands.payCash;
                                          }),
                                  child: Container(
                                    height: 30,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: _travelMode == m.$1 ? const Color(0xFF1C8F7A) : const Color(0xFFF1F5F2),
                                      borderRadius: BorderRadius.circular(9),
                                    ),
                                    child: Text(m.$2, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: _travelMode == m.$1 ? Colors.white : const Color(0xFF4B5B4E)), maxLines: 1, overflow: TextOverflow.ellipsis),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      if (_travelMode == 'transit' && (_transitBoard != null || _transitAlight != null))
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            'Biniş: ${_transitBoard ?? '-'} · İniş: ${_transitAlight ?? '-'}',
                            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Color(0xFF3A6FA8)),
                          ),
                        ),
                      if (_travelMode == 'taxi' || _travelMode == 'transit') ...[
                        const SizedBox(height: 6),
                        if (_travelMode == 'transit') ...[
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'İstanbulkart: ${formatMoney(wm.istanbulKartKurus, whole: true)}',
                                  style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF4B5B4E)),
                                ),
                              ),
                              GestureDetector(
                                key: const Key('map_topup_card'),
                                onTap: inAction
                                    ? null
                                    : () async {
                                        final result = await ref.read(gameSessionProvider.notifier).topUpTransitCard(5000);
                                        if (!mounted || !context.mounted) return;
                                        showAppSnack(context, result.message, error: !result.ok);
                                      },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(color: const Color(0xFFE8F4EF), borderRadius: BorderRadius.circular(99)),
                                  child: const Text('+₺50 Yükle', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF1C8F7A))),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                        ],
                        Row(
                          children: [
                            Expanded(
                              child: _PayChip(
                                key: const Key('map_pay_cash'),
                                label: _travelMode == 'taxi' ? 'Nakit' : 'Tek biniş',
                                selected: _paymentMethod == MapCommands.payCash,
                                onTap: inAction ? null : () => setState(() => _paymentMethod = MapCommands.payCash),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: _PayChip(
                                key: Key(_travelMode == 'taxi' ? 'map_pay_bank_card' : 'map_pay_transit_card'),
                                label: _travelMode == 'taxi'
                                    ? (activeCards.isEmpty ? 'Banka kartı (yok)' : 'Banka kartı')
                                    : 'İstanbulkart',
                                selected: _paymentMethod ==
                                    (_travelMode == 'taxi' ? MapCommands.payBankCard : MapCommands.payTransitCard),
                                onTap: inAction
                                    ? null
                                    : () => setState(() {
                                          _paymentMethod = _travelMode == 'taxi'
                                              ? MapCommands.payBankCard
                                              : MapCommands.payTransitCard;
                                        }),
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${quote.distanceKm.toStringAsFixed(1)} km · $detail'
                              ' · Varış ${GameClock.formatMinuteOfDay((session.state.time.absoluteGameMinutes + quote.minutes) % 1440)}'
                              '${cost > 0 ? ' · ${formatMoney(cost, whole: true)}' : ' · ücretsiz'}',
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF6E7B6E)),
                            ),
                          ),
                          const SizedBox(width: 6),
                          FilledButton(
                            key: const Key('map_travel_button'),
                            onPressed: inAction
                                ? null
                                : () async {
                                    final notifier = ref.read(gameSessionProvider.notifier);
                                    final cardId = activeCards.isEmpty ? null : activeCards.first.id;
                                    final result = b.isBuilding
                                        ? await notifier.startTravel(
                                            targetId: b.id,
                                            mode: _travelMode,
                                            paymentMethod: paymentMode,
                                            cardId: cardId,
                                          )
                                        : await notifier.startTravelToPoint(
                                            targetId: b.id,
                                            targetName: b.name,
                                            lat: b.lat,
                                            lon: b.lon,
                                            mode: _travelMode,
                                            paymentMethod: paymentMode,
                                            cardId: cardId,
                                          );
                                    if (!mounted || !context.mounted) return;
                                    if (result.ok) {
                                      setState(() {
                                        _selected = null;
                                        _selectedPoi = null;
                                      });
                                    }
                                    showAppSnack(context, result.message, error: !result.ok);
                                  },
                            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1C8F7A), foregroundColor: Colors.white, disabledBackgroundColor: const Color(0xFFB7C7C0), minimumSize: const Size(0, 34), padding: const EdgeInsets.symmetric(horizontal: 14)),
                            child: Text(inAction ? '$actionSpeed× yolda' : 'Yola Çık', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                          ),
                        ],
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

class _PayChip extends StatelessWidget {
  const _PayChip({super.key, required this.label, required this.selected, this.onTap});

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 28,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF2F6FED) : const Color(0xFFF1F5F2),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            color: selected ? Colors.white : const Color(0xFF4B5B4E),
          ),
        ),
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
    required this.pois,
    required this.selected,
    required this.selectedPoi,
    required this.routeTarget,
    required this.route,
    required this.storeLat,
    required this.storeLon,
    required this.playerLat,
    required this.playerLon,
    required this.ownedIds,
    required this.zoom,
  });

  final Map<String, dynamic> map;
  final _MapProjection projection;
  final List<BuildingDef> buildings;
  final List<_MapPoi> pois;
  final BuildingDef? selected;
  final _MapPoi? selectedPoi;
  final _PlaceTarget? routeTarget;
  final RoutePath? route;
  final double storeLat;
  final double storeLon;
  final double playerLat;
  final double playerLon;
  final Set<String> ownedIds;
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
      if (zoom >= 1.3) {
        // Hafif eğimli üstten bakış: gövde + çatı katmanı.
        final lift = (wp < hp ? wp : hp).clamp(1.0, 4.5) * 0.55;
        final side = rect.shift(Offset(lift * 0.4, lift));
        canvas.drawRect(side, Paint()..color = const Color(0xFFC9BCA6));
        final roof = rect.shift(Offset(-lift * 0.25, -lift * 0.45));
        canvas.drawRect(roof, bPaint);
        if (zoom >= 1.8) canvas.drawRect(roof, bOutline);
      } else {
        canvas.drawRect(rect, bPaint);
      }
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

    // POIs (zoomed in)
    if (zoom >= 1.5) {
      for (final poi in pois) {
        final o = proj.project(poi.lon, poi.lat);
        if (o.dx < -6 || o.dx > size.width + 6 || o.dy < -6 || o.dy > size.height + 6) continue;
        final isSelected = selectedPoi?.id == poi.id;
        final r = isSelected ? 5.0 : 2.4;
        canvas.drawCircle(o, r + 1.1, Paint()..color = Colors.white.withValues(alpha: 0.85));
        canvas.drawCircle(o, r, Paint()..color = _poiColor(poi.category));
      }
    }

    // Own store marker
    final storePos = proj.project(storeLon, storeLat);
    canvas.drawCircle(storePos, 7, Paint()..color = const Color(0xFF2F6FED));
    canvas.drawCircle(storePos, 7, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = Colors.white);
    _label(canvas, 'Marketin', storePos + const Offset(9, -6), const Color(0xFF2F6FED));

    // Player marker
    final playerPos = proj.project(playerLon, playerLat);

    // Route along the road network (falls back to a straight line)
    if (routeTarget != null) {
      final target = proj.project(routeTarget!.lon, routeTarget!.lat);
      final path = Path()..moveTo(playerPos.dx, playerPos.dy);
      final roadRoute = route;
      if (roadRoute != null && roadRoute.points.isNotEmpty) {
        for (final pt in roadRoute.points) {
          final o = proj.project(pt.lon, pt.lat);
          path.lineTo(o.dx, o.dy);
        }
      }
      path.lineTo(target.dx, target.dy);
      final casing = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.9);
      final routePaint = Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0xFF1C8F7A)
        ..strokeWidth = 3.4
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round;
      canvas.drawPath(path, casing);
      canvas.drawPath(path, routePaint);
      canvas.drawCircle(target, 6, Paint()..color = const Color(0xFF1C8F7A));
    }

    // Game buildings (purchasable)
    for (final b in buildings) {
      final p = proj.project(b.lon, b.lat);
      final isSelected = selected?.id == b.id;
      final isOwned = ownedIds.contains(b.id);
      final color = switch (b.kind) {
        'ev' || 'daire' => const Color(0xFFE07A3F),
        'dukkan' => const Color(0xFF7A4FD0),
        'ofis' => const Color(0xFF2F6FED),
        'depo' => const Color(0xFF7A7A7A),
        _ => const Color(0xFFE07A3F),
      };
      final r = isSelected ? 7.0 : 5.0;
      canvas.drawCircle(p, r + 2.5, Paint()..color = isOwned ? const Color(0xFFF1C232) : Colors.white);
      canvas.drawCircle(p, r, Paint()..color = color);
    }

    // Player dot on top
    canvas.drawCircle(playerPos, 8, Paint()..color = Colors.white);
    canvas.drawCircle(playerPos, 5.5, Paint()..color = const Color(0xFF1F2A21));
    _label(canvas, 'Sen', playerPos + const Offset(9, -6), const Color(0xFF1F2A21));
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
      old.selected != selected ||
      old.selectedPoi != selectedPoi ||
      old.routeTarget != routeTarget ||
      old.route != route ||
      old.zoom != zoom ||
      old.map != map ||
      old.projection.size != projection.size ||
      old.playerLat != playerLat ||
      old.playerLon != playerLon ||
      old.ownedIds.length != ownedIds.length;
}
