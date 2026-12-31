import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:math' as math;
import 'dart:typed_data';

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

// POI'ler haritada sürekli nokta olarak görünmez; dokunulan yere yakın bir POI
// varsa seçilir ve tek bir nokta olarak çizilir.

const double _mapTileSize = 4.0;
const double _tilePathZoom = 4.0;
const double _flatBuildingZoom = 4.0;
const double _detailed2_5dZoom = 1.3;
// Düşük yakınlaştırmada tek tek küçük binalar görünmez; yalnızca bu boyutun
// üzerindeki ayak izleri çizilerek hem görüntü sadeleşir hem çizim hızlanır.
const double _coarseBuildingMinPx = 0.4;

/// Ham harita verisinin bellekte sıkıştırılmış hali. JSON'daki 19 MB'lık
/// listeler çözüldükten sonra koordinatlar `Float32List` içine kopyalanır ve
/// ham ağaç serbest bırakılır.
class _MapSource {
  _MapSource({
    required this.bounds,
    required this.districts,
    required this.buildingCoords,
    required this.buildingOffsets,
    required this.roadCoords,
    required this.roadOffsets,
    required this.roadClasses,
  });

  final List<dynamic> bounds;
  final List<dynamic> districts;
  final Float32List buildingCoords;
  final Int32List buildingOffsets;
  final Float32List roadCoords;
  final Int32List roadOffsets;
  final Uint8List roadClasses;

  factory _MapSource.fromMap(Map<String, dynamic> map) {
    final rawBuildings = (map['buildings'] as List?) ?? const [];
    var totalPoints = 0;
    for (final b in rawBuildings) {
      totalPoints += (b as List).length ~/ 2;
    }
    final bCoords = Float32List(totalPoints * 2);
    final bOffsets = Int32List(rawBuildings.length + 1);
    var bp = 0;
    for (var i = 0; i < rawBuildings.length; i++) {
      bOffsets[i] = bp;
      final b = rawBuildings[i] as List;
      final n = b.length ~/ 2;
      for (var j = 0; j < n * 2; j++) {
        bCoords[bp * 2 + j] = (b[j] as num).toDouble();
      }
      bp += n;
    }
    bOffsets[rawBuildings.length] = bp;

    final rawRoads = (map['roads'] as List?) ?? const [];
    var roadPoints = 0;
    for (final r in rawRoads) {
      final pts = (r as Map)['p'] as List;
      roadPoints += pts.length ~/ 2;
    }
    final rCoords = Float32List(roadPoints * 2);
    final rOffsets = Int32List(rawRoads.length + 1);
    final rClasses = Uint8List(rawRoads.length);
    var rp = 0;
    for (var i = 0; i < rawRoads.length; i++) {
      final r = rawRoads[i] as Map;
      rOffsets[i] = rp;
      rClasses[i] = (r['c'] as num).round().clamp(0, 5);
      final pts = r['p'] as List;
      final n = pts.length ~/ 2;
      for (var j = 0; j < n * 2; j++) {
        rCoords[rp * 2 + j] = (pts[j] as num).toDouble();
      }
      rp += n;
    }
    rOffsets[rawRoads.length] = rp;

    return _MapSource(
      bounds: (map['bounds'] as List).cast<num>().toList(growable: false),
      districts: (map['districts'] as List?) ?? const [],
      buildingCoords: bCoords,
      buildingOffsets: bOffsets,
      roadCoords: rCoords,
      roadOffsets: rOffsets,
      roadClasses: rClasses,
    );
  }
}

/// Haritanın statik katmanları (ilçeler, binalar, yollar) için bir kez
/// hazırlanan birleşik yollar ve yüksek yakınlaştırmada görünür kareyi
/// çizmek için kullanılan karo indeksi.
class _MapGeometry {
  _MapGeometry({
    required this.districtFills,
    required this.districtOutline,
    required this.buildingsBase,
    required this.buildingsSide,
    required this.buildingsRoof,
    required this.coarseBase,
    required this.coarseSide,
    required this.coarseRoof,
    required this.roadFills,
    required this.roadCasings,
    required this.bldXY,
    required this.bldOffsets,
    required this.buildingTiles,
    required this.segXY,
    required this.segClasses,
    required this.roadTiles,
    required this.cols,
    required this.rows,
  })  : _buildingPathCache = List<Path?>.filled(buildingTiles.length, null),
        _roadPathCache = List<List<Path?>?>.filled(roadTiles.length, null);

  final List<Path> districtFills;
  final Path districtOutline;
  final Path buildingsBase;
  final Path buildingsSide;
  final Path buildingsRoof;
  final Path coarseBase;
  final Path coarseSide;
  final Path coarseRoof;
  final List<Path> roadFills;
  final List<Path> roadCasings;

  final Float32List bldXY;
  final Int32List bldOffsets;
  final List<List<int>?> buildingTiles;
  final Float32List segXY;
  final Uint8List segClasses;
  final List<List<int>?> roadTiles;
  final int cols;
  final int rows;

  // Yüksek zoom'da görünür karoların yolları ilk ziyarette bir kez kurulur;
  // sonraki her karede yalnızca hazır `Path`'ler birleştirilir.
  final List<Path?> _buildingPathCache;
  final List<List<Path?>?> _roadPathCache;

  static void _addPoly(Path path, Float32List xy, int start, int end, double dx, double dy) {
    if (end - start < 3) return;
    path.moveTo(xy[start * 2] + dx, xy[start * 2 + 1] + dy);
    for (var k = start + 1; k < end; k++) {
      path.lineTo(xy[k * 2] + dx, xy[k * 2 + 1] + dy);
    }
    path.close();
  }

  factory _MapGeometry.build(_MapSource src, _MapProjection proj) {
    final districtFills = <Path>[];
    final districtOutline = Path();
    for (final d in src.districts.cast<Map>()) {
      final path = Path();
      for (final ring in (d['rings'] as List).cast<List>()) {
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
      }
      districtFills.add(path);
      districtOutline.addPath(path, Offset.zero);
    }

    final cols = (proj.size.width / _mapTileSize).ceil().clamp(1, 100000);
    final rows = (proj.size.height / _mapTileSize).ceil().clamp(1, 100000);
    final buildingTiles = List<List<int>?>.filled(cols * rows, null);
    final bldXY = Float32List(src.buildingCoords.length);
    final base = Path();
    final side = Path();
    final roof = Path();
    final coarseBase = Path();
    final coarseSide = Path();
    final coarseRoof = Path();

    final nBuildings = src.buildingOffsets.length - 1;
    for (var i = 0; i < nBuildings; i++) {
      final start = src.buildingOffsets[i];
      final end = src.buildingOffsets[i + 1];
      if (end - start < 3) continue;
      var minX = double.infinity, maxX = -double.infinity;
      var minY = double.infinity, maxY = -double.infinity;
      for (var k = start; k < end; k++) {
        final lon = src.buildingCoords[k * 2];
        final lat = src.buildingCoords[k * 2 + 1];
        final o = proj.project(lon, lat);
        bldXY[k * 2] = o.dx;
        bldXY[k * 2 + 1] = o.dy;
        if (o.dx < minX) minX = o.dx;
        if (o.dx > maxX) maxX = o.dx;
        if (o.dy < minY) minY = o.dy;
        if (o.dy > maxY) maxY = o.dy;
      }
      _addPoly(base, bldXY, start, end, 0, 0);
      final w = maxX - minX;
      final h = maxY - minY;
      final lift = (w < h ? w : h).clamp(0.35, 4.5) * 0.55;
      _addPoly(side, bldXY, start, end, lift * 0.4, lift);
      _addPoly(roof, bldXY, start, end, -lift * 0.25, -lift * 0.45);
      if ((w > h ? w : h) >= _coarseBuildingMinPx) {
        _addPoly(coarseBase, bldXY, start, end, 0, 0);
        _addPoly(coarseSide, bldXY, start, end, lift * 0.4, lift);
        _addPoly(coarseRoof, bldXY, start, end, -lift * 0.25, -lift * 0.45);
      }
      final tx = (((minX + maxX) * 0.5) / _mapTileSize).floor().clamp(0, cols - 1);
      final ty = (((minY + maxY) * 0.5) / _mapTileSize).floor().clamp(0, rows - 1);
      (buildingTiles[ty * cols + tx] ??= <int>[]).add(i);
    }

    final roadFills = List.generate(6, (_) => Path());
    final roadCasings = List.generate(6, (_) => Path());
    final roadTiles = List<List<int>?>.filled(cols * rows, null);
    final nRoads = src.roadOffsets.length - 1;
    var segCount = 0;
    for (var i = 0; i < nRoads; i++) {
      final n = src.roadOffsets[i + 1] - src.roadOffsets[i];
      if (n >= 2) segCount += n - 1;
    }
    final segXY = Float32List(segCount * 4);
    final segClasses = Uint8List(segCount);
    var si = 0;
    for (var i = 0; i < nRoads; i++) {
      final start = src.roadOffsets[i];
      final end = src.roadOffsets[i + 1];
      if (end - start < 2) continue;
      final cls = src.roadClasses[i];
      final fill = roadFills[cls];
      final casing = roadCasings[cls];
      var prevX = 0.0, prevY = 0.0;
      for (var k = start; k < end; k++) {
        final o = proj.project(src.roadCoords[k * 2], src.roadCoords[k * 2 + 1]);
        if (k == start) {
          fill.moveTo(o.dx, o.dy);
          casing.moveTo(o.dx, o.dy);
        } else {
          fill.lineTo(o.dx, o.dy);
          casing.lineTo(o.dx, o.dy);
          final baseIdx = si * 4;
          segXY[baseIdx] = prevX;
          segXY[baseIdx + 1] = prevY;
          segXY[baseIdx + 2] = o.dx;
          segXY[baseIdx + 3] = o.dy;
          segClasses[si] = cls;
          final mx = (prevX + o.dx) * 0.5;
          final my = (prevY + o.dy) * 0.5;
          final tx = (mx / _mapTileSize).floor().clamp(0, cols - 1);
          final ty = (my / _mapTileSize).floor().clamp(0, rows - 1);
          (roadTiles[ty * cols + tx] ??= <int>[]).add(si);
          si++;
        }
        prevX = o.dx;
        prevY = o.dy;
      }
    }

    return _MapGeometry(
      districtFills: districtFills,
      districtOutline: districtOutline,
      buildingsBase: base,
      buildingsSide: side,
      buildingsRoof: roof,
      coarseBase: coarseBase,
      coarseSide: coarseSide,
      coarseRoof: coarseRoof,
      roadFills: roadFills,
      roadCasings: roadCasings,
      bldXY: bldXY,
      bldOffsets: src.buildingOffsets,
      buildingTiles: buildingTiles,
      segXY: segXY,
      segClasses: segClasses,
      roadTiles: roadTiles,
      cols: cols,
      rows: rows,
    );
  }

  Path _buildingPathAt(int tileIndex) {
    final cached = _buildingPathCache[tileIndex];
    if (cached != null) return cached;
    final path = Path();
    final list = buildingTiles[tileIndex];
    if (list != null) {
      for (final i in list) {
        _addPoly(path, bldXY, bldOffsets[i], bldOffsets[i + 1], 0, 0);
      }
    }
    _buildingPathCache[tileIndex] = path;
    return path;
  }

  List<Path?> _roadPathsAt(int tileIndex) {
    final cached = _roadPathCache[tileIndex];
    if (cached != null) return cached;
    final paths = List<Path?>.filled(6, null);
    final list = roadTiles[tileIndex];
    if (list != null) {
      for (final i in list) {
        final cls = segClasses[i];
        final p = paths[cls] ??= Path();
        final b = i * 4;
        p.moveTo(segXY[b], segXY[b + 1]);
        p.lineTo(segXY[b + 2], segXY[b + 3]);
      }
    }
    _roadPathCache[tileIndex] = paths;
    return paths;
  }

  /// Görünür sahne dikdörtgenine komşu karolardaki binaların birleşik yolu.
  Path visibleBuildingsPath(Rect sceneRect) {
    final path = Path();
    final minTx = ((sceneRect.left - _mapTileSize) / _mapTileSize).floor().clamp(0, cols - 1);
    final maxTx = ((sceneRect.right + _mapTileSize) / _mapTileSize).floor().clamp(0, cols - 1);
    final minTy = ((sceneRect.top - _mapTileSize) / _mapTileSize).floor().clamp(0, rows - 1);
    final maxTy = ((sceneRect.bottom + _mapTileSize) / _mapTileSize).floor().clamp(0, rows - 1);
    for (var ty = minTy; ty <= maxTy; ty++) {
      for (var tx = minTx; tx <= maxTx; tx++) {
        final idx = ty * cols + tx;
        if (buildingTiles[idx] == null) continue;
        path.addPath(_buildingPathAt(idx), Offset.zero);
      }
    }
    return path;
  }

  /// Görünür sahne dikdörtgenine komşu karolardaki yol parçalarından
  /// sınıf başına yollar üretir.
  List<Path> visibleRoadPaths(Rect sceneRect) {
    final paths = List.generate(6, (_) => Path());
    final minTx = ((sceneRect.left - _mapTileSize) / _mapTileSize).floor().clamp(0, cols - 1);
    final maxTx = ((sceneRect.right + _mapTileSize) / _mapTileSize).floor().clamp(0, cols - 1);
    final minTy = ((sceneRect.top - _mapTileSize) / _mapTileSize).floor().clamp(0, rows - 1);
    final maxTy = ((sceneRect.bottom + _mapTileSize) / _mapTileSize).floor().clamp(0, rows - 1);
    for (var ty = minTy; ty <= maxTy; ty++) {
      for (var tx = minTx; tx <= maxTx; tx++) {
        final idx = ty * cols + tx;
        if (roadTiles[idx] == null) continue;
        final tile = _roadPathsAt(idx);
        for (var cls = 0; cls < 6; cls++) {
          final p = tile[cls];
          if (p != null) paths[cls].addPath(p, Offset.zero);
        }
      }
    }
    return paths;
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

class _HaritaAppScreenState extends ConsumerState<HaritaAppScreen> with SingleTickerProviderStateMixin {
  final TransformationController _transform = TransformationController();
  final ValueNotifier<int> _mapRepaint = ValueNotifier<int>(0);
  AnimationController? _zoomAnim;
  Matrix4Tween? _zoomTween;
  Matrix4? _zoomTarget;
  _MapSource? _source;
  List<dynamic>? _bounds;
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
  String? _lastActionId;
  String? _error;
  Size _mapSize = Size.zero;
  _MapGeometry? _geometry;
  Size _geometrySize = Size.zero;
  double _lastNotifyScale = 1;
  int _lastScaleBucket = 0;

  static const _storeLon = 29.0300;
  static const _storeLat = 40.9900;
  static const _minScale = 1.0;
  double _maxScale = 292.5;
  static const _zoomStep = 2.0;

  @override
  void initState() {
    super.initState();
    _transform.addListener(_onTransformChanged);
    ref.listenManual<AsyncValue<GameSession?>>(gameSessionProvider, (prev, next) {
      final session = next.valueOrNull;
      if (session == null) return;
      final action = session.state.time.activeActionId;
      final wasTraveling = _lastActionId?.startsWith('travel:') ?? false;
      _lastActionId = action;
      final route = session.state.worldMap.activeRoute;
      // Yolculuk tamamlanınca rota kartı ve çizgi kapanır.
      if (wasTraveling && action == null && route == null && mounted) {
        setState(() {
          _routeTarget = null;
          _route = null;
          _transitBoard = null;
          _transitAlight = null;
        });
      }
    });
    _load();
  }

  @override
  void dispose() {
    _transform.removeListener(_onTransformChanged);
    _zoomAnim?.dispose();
    _mapRepaint.dispose();
    _transform.dispose();
    super.dispose();
  }

  int _scaleBucket(double scale) => (math.log(scale) / math.log(1.35)).floor();

  /// Yakınlaştırma değiştikçe taban haritayı yeniden çizer. Düşük zoom'da
  /// yalnızca ölçek kovası değişince, yüksek zoom'da (karo kırpma) her
  /// değişimde; böylece harita akıcı kalır.
  void _onTransformChanged() {
    final scale = _transform.value.getMaxScaleOnAxis();
    if (scale >= _tilePathZoom || _lastNotifyScale >= _tilePathZoom) {
      _lastNotifyScale = scale;
      _lastScaleBucket = _scaleBucket(scale);
      _mapRepaint.value++;
      return;
    }
    final bucket = _scaleBucket(scale);
    if (bucket != _lastScaleBucket) {
      _lastScaleBucket = bucket;
      _lastNotifyScale = scale;
      _mapRepaint.value++;
    }
  }

  void _forceMapRepaint() {
    final scale = _transform.value.getMaxScaleOnAxis();
    _lastNotifyScale = scale;
    _lastScaleBucket = _scaleBucket(scale);
    _mapRepaint.value++;
  }

  void _animateTo(Matrix4 target) {
    _zoomTarget = target;
    final anim = _zoomAnim ??= AnimationController(vsync: this, duration: const Duration(milliseconds: 220));
    _zoomTween = Matrix4Tween(begin: _transform.value.clone(), end: target);
    anim
      ..removeListener(_applyZoomTween)
      ..addListener(_applyZoomTween)
      ..removeStatusListener(_onZoomAnimStatus)
      ..addStatusListener(_onZoomAnimStatus)
      ..forward(from: 0);
  }

  void _applyZoomTween() {
    final anim = _zoomAnim;
    final tween = _zoomTween;
    if (anim == null || tween == null) return;
    final curved = Curves.easeOutCubic.transform(anim.value);
    _transform.value = tween.transform(curved);
  }

  void _onZoomAnimStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _zoomTarget = null;
      _forceMapRepaint();
    }
  }

  /// [focal] (harita alanına göre ekran pikseli) noktasını sabit tutarak
  /// verilen orana yakınlaştırır; hedef matris sınırlar içine kıstırılır.
  Matrix4 _zoomedMatrix(Matrix4 base, double factor, Offset focal) {
    final size = _mapSize;
    final current = base.getMaxScaleOnAxis();
    final next = (current * factor).clamp(_minScale, _maxScale);
    final inverse = Matrix4.copy(base)..invert();
    final scene = MatrixUtils.transformPoint(inverse, focal);
    final tx = (focal.dx - scene.dx * next).clamp(size.width - size.width * next, 0.0);
    final ty = (focal.dy - scene.dy * next).clamp(size.height - size.height * next, 0.0);
    return Matrix4.identity()
      ..setEntry(0, 0, next)
      ..setEntry(1, 1, next)
      ..setEntry(0, 3, tx)
      ..setEntry(1, 3, ty);
  }

  void _zoomBy(double factor, {Offset? focal}) {
    final size = _mapSize;
    if (size == Size.zero) return;
    final base = _zoomTarget ?? _transform.value;
    final current = base.getMaxScaleOnAxis();
    final next = (current * factor).clamp(_minScale, _maxScale);
    if ((next - current).abs() < 0.001) return;
    final center = focal ?? Offset(size.width / 2, size.height / 2);
    _animateTo(_zoomedMatrix(base, factor, center));
  }

  Future<void> _load() async {
    try {
      // Ayrıntılı OSM vektör verisi (binalar, yollar, POI'ler) sıkıştırılmış
      // olarak gelir; JSON çözülüp koordinatlar Float32List'e kopyalanınca
      // büyük geçici ağaç serbest bırakılır.
      final rawBytes = await rootBundle.load('assets/map/istanbul_map.json.gz');
      final rawMap = utf8.decode(
        gzip.decode(rawBytes.buffer.asUint8List(rawBytes.offsetInBytes, rawBytes.lengthInBytes)),
      );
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
      final source = _MapSource.fromMap(map);
      if (!mounted) return;
      setState(() {
        _source = source;
        _bounds = source.bounds;
        _pois = pois;
      });
      // İlk açılışta harita oyuncunun bulunduğu yere odaklanır.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _focusOnPlayer(animate: false);
      });
      // Rota grafiği haritadan sonra arka planda yüklenir.
      try {
        final rawGraph = await rootBundle.loadString('assets/map/route_graph.json');
        final graph = RouteGraph.fromJson(Map<String, dynamic>.from(jsonDecode(rawGraph) as Map));
        if (!mounted) return;
        setState(() {
          _routeGraph = graph;
          final session = ref.read(gameSessionProvider).valueOrNull ?? widget.session;
          final active = session.state.worldMap.activeRoute;
          if (active != null) {
            _restoreActiveRoute(graph);
          } else if (_routeTarget != null && _route == null) {
            final t = _routeTarget!;
            final wm = session.state.worldMap;
            _route = graph.findRoute(fromLon: wm.lon, fromLat: wm.lat, toLon: t.lon, toLat: t.lat);
          }
        });
      } catch (_) {
        // Rota grafiği yoksa rota düz çizgi olarak gösterilir.
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Harita verisi yüklenemedi: $e');
    }
  }

  /// Uygulama yolculuk sırasındayken (harita yeniden açıldığında) rota kartını
  /// ve çizgiyi mevcut yolculukla eşler.
  void _restoreActiveRoute([RouteGraph? graph]) {
    final session = ref.read(gameSessionProvider).valueOrNull ?? widget.session;
    final active = session.state.worldMap.activeRoute;
    if (active == null) return;
    _routeTarget ??= _PlaceTarget(
      id: active.targetId,
      name: active.targetName,
      lat: active.targetLat,
      lon: active.targetLon,
      isBuilding: !active.isPoi,
    );
    _travelMode = active.mode;
    _paymentMethod = active.mode == 'transit' ? MapCommands.payTransitCard : MapCommands.payCash;
    final g = graph ?? _routeGraph;
    if (g != null) {
      _route ??= g.findRoute(
        fromLon: active.fromLon,
        fromLat: active.fromLat,
        toLon: active.targetLon,
        toLat: active.targetLat,
      );
    }
    final board = _nearestTransit(active.fromLat, active.fromLon);
    final alight = _nearestTransit(active.targetLat, active.targetLon);
    _transitBoard ??= board == null ? null : '${board.name} (${_transitLineLabel(board)})';
    _transitAlight ??= alight == null ? null : '${alight.name} (${_transitLineLabel(alight)})';
  }

  /// Oyuncunun bulunduğu yere odaklar; ilk açılışta yakın çevreyi gösterir.
  void _focusOnPlayer({bool animate = true}) {
    final bounds = _bounds;
    if (bounds == null || _mapSize == Size.zero) return;
    final session = ref.read(gameSessionProvider).valueOrNull ?? widget.session;
    final wm = session.state.worldMap;
    final proj = _MapProjection(bounds, _mapSize);
    final p = proj.project(wm.lon, wm.lat);
    // İlk açılışta yakın çevre (1.8×); konum butonu mevcut zoom'u korur.
    final current = (_zoomTarget ?? _transform.value).getMaxScaleOnAxis();
    final scale = animate ? (current < 1.8 ? 1.8 : current.clamp(1.8, _maxScale)) : 1.8;
    final maxX = _mapSize.width - _mapSize.width * scale;
    final maxY = _mapSize.height - _mapSize.height * scale;
    final tx = (_mapSize.width / 2 - p.dx * scale).clamp(maxX, 0.0);
    final ty = (_mapSize.height / 2 - p.dy * scale).clamp(maxY, 0.0);
    final m = Matrix4.identity()
      ..setEntry(0, 0, scale)
      ..setEntry(1, 1, scale)
      ..setEntry(0, 3, tx)
      ..setEntry(1, 3, ty);
    _restoreActiveRoute();
    if (animate) {
      _animateTo(m);
    } else {
      _transform.value = m;
      _forceMapRepaint();
    }
  }

  void _resetView() {
    _zoomTarget = null;
    _animateTo(Matrix4.identity());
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
    final bounds = _bounds;
    if (bounds == null || _mapSize == Size.zero) return;
    final session = ref.read(gameSessionProvider).valueOrNull ?? widget.session;
    final scene = _transform.toScene(details.localPosition);
    final scale = _transform.value.getMaxScaleOnAxis();
    final proj = _MapProjection(bounds, _mapSize);
    final storePos = proj.project(_storeLon, _storeLat);
    // Dokunma yarıçapları ekran pikseli cinsindendir; sahne koordinatına
    // yakınlaştırma oranına bölünerek çevrilir.
    if ((storePos - scene).distance <= 22 / scale) {
      setState(() {
        _selected = null;
        _selectedPoi = null;
      });
      _showOwnStoreSheet();
      return;
    }
    BuildingDef? best;
    var bestDist = 26 / scale;
    for (final b in session.content.buildings) {
      final p = proj.project(b.lon, b.lat);
      final d = (p - scene).distance;
      if (d < bestDist) {
        bestDist = d;
        best = b;
      }
    }
    if (best != null) {
      setState(() {
        _selected = best;
        _selectedPoi = null;
      });
      _showBuildingSheet(best);
      return;
    }
    // POI'ler haritada sürekli nokta olarak görünmez; dokunulan yere yakın bir
    // POI varsa seçilir ve tek nokta olarak gösterilir.
    _MapPoi? bestPoi;
    var bestPoiDist = 22 / scale;
    for (final poi in _pois) {
      final p = proj.project(poi.lon, poi.lat);
      final d = (p - scene).distance;
      if (d < bestPoiDist) {
        bestPoiDist = d;
        bestPoi = poi;
      }
    }
    if (bestPoi != null) {
      setState(() {
        _selectedPoi = bestPoi;
        _selected = null;
      });
      _showPoiSheet(bestPoi);
      return;
    }
    // Boş bir yere dokununca seçim işareti kaldırılır.
    if (_selected != null || _selectedPoi != null) {
      setState(() {
        _selected = null;
        _selectedPoi = null;
      });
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
    final source = _source;
    final bounds = _bounds;
    if (source == null || bounds == null) {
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
              final size = Size(constraints.maxWidth, constraints.maxHeight);
              _mapSize = size;
              final proj = _MapProjection(bounds, size);
              // En yüksek yakınlaştırma OpenStreetMap zoom 19 (20 m / 50 ft
              // ölçek çubuğu) seviyesine denk gelir.
              _maxScale = 111320 * 524288 / (proj.scale * 156543.03392 * proj.cosLat);
              if (_geometry == null || _geometrySize != size) {
                _geometry = _MapGeometry.build(source, proj);
                _geometrySize = size;
              }
              final geometry = _geometry!;
              return Stack(
                children: [
                  Positioned.fill(
                    child: GestureDetector(
                      key: const Key('harita_map'),
                      onTapUp: _onTapUp,
                      child: InteractiveViewer(
                        transformationController: _transform,
                        minScale: _minScale,
                        maxScale: _maxScale,
                        scaleFactor: 160,
                        trackpadScrollCausesScale: true,
                        onInteractionStart: (_) {
                          _zoomAnim?.stop();
                          _zoomTarget = null;
                        },
                        onInteractionEnd: (_) => _forceMapRepaint(),
                        child: RepaintBoundary(
                          child: SizedBox(
                            width: size.width,
                            height: size.height,
                            child: CustomPaint(
                              painter: _MapPainter(
                                geometry: geometry,
                                transform: _transform,
                                repaint: _mapRepaint,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  // İşaretçiler, etiketler ve rota; yakınlaştırmadan bağımsız
                  // olarak sabit ekran boyutunda, haritanın üzerine çizilir.
                  Positioned.fill(
                    child: IgnorePointer(
                      child: AnimatedBuilder(
                        animation: _transform,
                        builder: (context, _) => CustomPaint(
                          painter: _MapOverlayPainter(
                            projection: proj,
                            matrix: _transform.value,
                            selected: _selected,
                            selectedPoi: _selectedPoi,
                            routeTarget: painterTarget,
                            route: painterRoute,
                            storeLat: _storeLat,
                            storeLon: _storeLon,
                            playerLat: displayLat,
                            playerLon: displayLon,
                            ownedIds: session.state.worldMap.ownedBuildingIds.toSet(),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          const Positioned(
            left: 10,
            top: 10,
            child: _MapBadge(),
          ),
          Positioned(
            right: 10,
            top: 54,
            child: Column(
              children: [
                _MapControlButton(key: const Key('map_zoom_in'), icon: Icons.add_rounded, tooltip: 'Yakınlaştır', onTap: () => _zoomBy(_zoomStep)),
                const SizedBox(height: 6),
                _MapControlButton(key: const Key('map_zoom_out'), icon: Icons.remove_rounded, tooltip: 'Uzaklaştır', onTap: () => _zoomBy(1 / _zoomStep)),
                const SizedBox(height: 6),
                _MapControlButton(key: const Key('map_locate'), icon: Icons.my_location_rounded, tooltip: 'Konumuma git', onTap: () => _focusOnPlayer()),
                const SizedBox(height: 6),
                _MapControlButton(key: const Key('map_reset'), icon: Icons.map_outlined, tooltip: 'Tümünü göster', onTap: _resetView),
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
                          if (!inAction)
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

class _MapBadge extends StatelessWidget {
  const _MapBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(99)),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.map_rounded, size: 15, color: Color(0xFF1C8F7A)),
          SizedBox(width: 5),
          Text('İstanbul · 6 pilot ilçe', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF1F2A21))),
        ],
      ),
    );
  }
}

class _MapControlButton extends StatelessWidget {
  const _MapControlButton({super.key, required this.icon, required this.tooltip, required this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.white,
        shape: const CircleBorder(),
        elevation: 2,
        shadowColor: const Color(0x44000000),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: 38, height: 38, child: Icon(icon, size: 19, color: const Color(0xFF1F2A21))),
        ),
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

class _RoadStyle {
  const _RoadStyle(this.minWidth, this.maxWidth, this.color, this.casing);
  // Genişlikler ekran pikseli cinsindendir: 1× genel görünümde ince,
  // yakınlaştıkça tam genişliğe ulaşır.
  final double minWidth;
  final double maxWidth;
  final Color color;
  final Color casing;
}

_RoadStyle _roadStyle(int cls) {
  switch (cls) {
    case 0:
      return const _RoadStyle(1.6, 5.4, _mapRoadMajor, Color(0xFFD58A3B));
    case 1:
      return const _RoadStyle(1.3, 4.0, _mapRoadPrimary, Color(0xFFD9A94B));
    case 2:
      return const _RoadStyle(1.0, 3.2, Color(0xFFF8D792), Color(0xFFD9BE7F));
    case 3:
      return const _RoadStyle(0.8, 2.6, _mapRoadMinor, Color(0xFFD9D2C3));
    case 4:
      return const _RoadStyle(0.65, 2.0, _mapRoadMinor, Color(0xFFDAD4C8));
    default:
      return const _RoadStyle(0.5, 1.3, Color(0xFFF7F2E8), Color(0xFFDCD4C6));
  }
}

/// Yol sınıfının bu yakınlaştırmada görünüp görünmeyeceği: uzaktan bakışta
/// yalnızca ana arterler kalır, yaklaştıkça ara sokaklar ve patikalar eklenir.
bool _roadVisible(int cls, double scale) {
  if (cls == 5) return scale >= 2.5;
  if (cls == 4) return scale >= 1.25;
  return true;
}

/// 1× ile 12× arasında yol genişliğini yumuşakça büyütür (log ölçek).
double _roadZoomT(double scale) => (math.log(scale) / math.log(12)).clamp(0.0, 1.0);

double _roadScreenWidth(int cls, double t, {required bool casing}) {
  final style = _roadStyle(cls);
  final w = style.minWidth + (style.maxWidth - style.minWidth) * t;
  return casing ? w + 0.45 + 0.65 * t : w;
}

/// Taban harita: ilçeler, bina ayak izleri ve yollar. Yalnızca statik
/// geometriden oluşur; seçim/rota/oyuncu gibi işaretler ayrı katmanda çizilir.
class _MapPainter extends CustomPainter {
  _MapPainter({
    required this.geometry,
    required this.transform,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final _MapGeometry geometry;
  final TransformationController transform;

  @override
  void paint(Canvas canvas, Size size) {
    final matrix = transform.value;
    final scale = matrix.getMaxScaleOnAxis();
    final inverse = Matrix4.copy(matrix)..invert();
    final visible = Rect.fromPoints(
      MatrixUtils.transformPoint(inverse, Offset.zero),
      MatrixUtils.transformPoint(inverse, Offset(size.width, size.height)),
    );
    final useTiles = scale >= _tilePathZoom;

    canvas.drawRect(Offset.zero & size, Paint()..color = _mapSea);

    // İlçe kara poligonları (önceden hesaplanmış birleşik yollar).
    const districtFills = [Color(0xFFF1ECDD), Color(0xFFECE6D6), Color(0xFFF4EFE2)];
    for (var di = 0; di < geometry.districtFills.length; di++) {
      canvas.drawPath(geometry.districtFills[di], Paint()..color = districtFills[di % districtFills.length]);
    }
    canvas.drawPath(
      geometry.districtOutline,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4 / scale
        ..color = const Color(0xFFBFB49C),
    );

    // Bina ayak izleri: düşük zoom'da yalnızca büyük binalar (2.5D), yakından
    // görünür karedeki gerçek OSM ayak izleri (düz + ince kontur).
    if (scale < _detailed2_5dZoom) {
      canvas.drawPath(geometry.coarseBase, Paint()..color = _mapBuilding);
    } else if (scale < _flatBuildingZoom) {
      canvas.drawPath(geometry.coarseSide, Paint()..color = const Color(0xFFC9BCA6));
      canvas.drawPath(geometry.coarseRoof, Paint()..color = _mapBuilding);
      canvas.drawPath(
        geometry.coarseRoof,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.5 / scale
          ..color = const Color(0xFFBDB29E),
      );
    } else {
      final path = geometry.visibleBuildingsPath(visible);
      canvas.drawPath(path, Paint()..color = _mapBuilding);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.55 / scale
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0xFFB8AB94),
      );
    }

    // Yollar: dar sokaklardan ana yollara doğru katmanlanır. Genişlikler
    // ekran pikseli cinsindendir; zoom arttıkça şişmemesi için ölçeğe bölünür.
    // Yüksek zoom'da yalnızca görünür karedeki karo parçaları çizilir.
    final tileRoadPaths = useTiles ? geometry.visibleRoadPaths(visible) : null;
    final t = _roadZoomT(scale);
    final cap = tileRoadPaths != null ? StrokeCap.round : StrokeCap.butt;
    final join = tileRoadPaths != null || scale >= 2.5 ? StrokeJoin.round : StrokeJoin.bevel;
    for (var cls = 5; cls >= 0; cls--) {
      if (!_roadVisible(cls, scale)) continue;
      final style = _roadStyle(cls);
      final fillPath = tileRoadPaths != null ? tileRoadPaths[cls] : geometry.roadFills[cls];
      final casingPath = tileRoadPaths != null ? tileRoadPaths[cls] : geometry.roadCasings[cls];
      canvas.drawPath(
        casingPath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = cap
          ..strokeJoin = join
          ..strokeWidth = _roadScreenWidth(cls, t, casing: true) / scale
          ..color = style.casing,
      );
      canvas.drawPath(
        fillPath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = cap
          ..strokeJoin = join
          ..strokeWidth = _roadScreenWidth(cls, t, casing: false) / scale
          ..color = style.color,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MapPainter old) => old.geometry != geometry || old.transform != transform;
}

/// Haritanın üzerine, yakınlaştırmadan bağımsız sabit ekran boyutunda çizilen
/// katman: seçili nokta, kendi dükkânın, oyuncu ve rota. Haritada sürekli
/// nokta gösterilmez; nokta yalnızca dokunularak seçilen yer için belirir.
class _MapOverlayPainter extends CustomPainter {
  _MapOverlayPainter({
    required this.projection,
    required this.matrix,
    required this.selected,
    required this.selectedPoi,
    required this.routeTarget,
    required this.route,
    required this.storeLat,
    required this.storeLon,
    required this.playerLat,
    required this.playerLon,
    required this.ownedIds,
  });

  final _MapProjection projection;
  final Matrix4 matrix;
  final BuildingDef? selected;
  final _MapPoi? selectedPoi;
  final _PlaceTarget? routeTarget;
  final RoutePath? route;
  final double storeLat;
  final double storeLon;
  final double playerLat;
  final double playerLon;
  final Set<String> ownedIds;

  Offset _screen(double lon, double lat) => MatrixUtils.transformPoint(matrix, projection.project(lon, lat));

  @override
  void paint(Canvas canvas, Size size) {
    final white = Paint()..color = Colors.white;
    final playerPos = _screen(playerLon, playerLat);

    // Rota, oyuncudan hedefe yol ağı boyunca (yoksa düz çizgi).
    final target = routeTarget;
    if (target != null) {
      final targetPos = _screen(target.lon, target.lat);
      final path = Path()..moveTo(playerPos.dx, playerPos.dy);
      final roadRoute = route;
      if (roadRoute != null && roadRoute.points.isNotEmpty) {
        for (final pt in roadRoute.points) {
          final o = _screen(pt.lon, pt.lat);
          path.lineTo(o.dx, o.dy);
        }
      }
      path.lineTo(targetPos.dx, targetPos.dy);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round
          ..color = Colors.white.withValues(alpha: 0.9),
      );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = const Color(0xFF1C8F7A)
          ..strokeWidth = 4
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawCircle(targetPos, 8, white);
      canvas.drawCircle(targetPos, 5.5, Paint()..color = const Color(0xFF1C8F7A));
    }

    // Seçilen POI tek nokta olarak işaretlenir.
    final poi = selectedPoi;
    if (poi != null) {
      final o = _screen(poi.lon, poi.lat);
      canvas.drawCircle(o, 10, white);
      canvas.drawCircle(o, 7, Paint()..color = _poiColor(poi.category));
      canvas.drawCircle(o, 7, Paint()..style = PaintingStyle.stroke..strokeWidth = 2.5..color = const Color(0xFF1F2A21));
    }

    // Seçilen satılık bina tek nokta olarak işaretlenir.
    final building = selected;
    if (building != null) {
      final o = _screen(building.lon, building.lat);
      final color = switch (building.kind) {
        'ev' || 'daire' => const Color(0xFFE07A3F),
        'dukkan' => const Color(0xFF7A4FD0),
        'ofis' => const Color(0xFF2F6FED),
        'depo' => const Color(0xFF7A7A7A),
        _ => const Color(0xFFE07A3F),
      };
      final isOwned = ownedIds.contains(building.id);
      canvas.drawCircle(o, 11, Paint()..color = isOwned ? const Color(0xFFF1C232) : Colors.white);
      canvas.drawCircle(o, 8, Paint()..color = color);
      canvas.drawCircle(o, 8, Paint()..style = PaintingStyle.stroke..strokeWidth = 2.5..color = const Color(0xFF1F2A21));
    }

    // Kendi dükkânın.
    final storePos = _screen(storeLon, storeLat);
    canvas.drawCircle(storePos, 9, white);
    canvas.drawCircle(storePos, 6.5, Paint()..color = const Color(0xFF2F6FED));
    _label(canvas, 'Marketin', storePos + const Offset(12, -9), const Color(0xFF2F6FED));

    // Oyuncu.
    canvas.drawCircle(playerPos, 10, white);
    canvas.drawCircle(playerPos, 7, Paint()..color = const Color(0xFF1F2A21));
    canvas.drawCircle(playerPos, 2.6, white);
    _label(canvas, 'Sen', playerPos + const Offset(12, -9), const Color(0xFF1F2A21));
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
  bool shouldRepaint(covariant _MapOverlayPainter old) =>
      old.matrix != matrix ||
      old.selected != selected ||
      old.selectedPoi != selectedPoi ||
      old.routeTarget != routeTarget ||
      old.route != route ||
      old.playerLat != playerLat ||
      old.playerLon != playerLon ||
      old.ownedIds.length != ownedIds.length;
}
