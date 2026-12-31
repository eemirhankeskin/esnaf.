import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../core/game_clock.dart';
import '../../core/money.dart';
import '../../domain/commands/food_commands.dart';
import '../../domain/commands/map_commands.dart';
import '../../domain/commands/time_commands.dart';
import '../../domain/content/content_models.dart';
import '../../domain/entities/world_map.dart';
import '../../domain/map/map_travel.dart';
import '../../domain/map/osm_building.dart';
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

/// Tek bir OSM binasının oyun içi kimliği, türü ve konumu. Haritadaki tüm
/// binalar seçilebilir, satın alınabilir ve en yüksek yakınlaştırmada ikonla
/// gösterilir.
class _MapBuilding {
  const _MapBuilding({
    required this.index,
    required this.osmId,
    required this.name,
    required this.kind,
    required this.areaM2,
    required this.street,
    required this.levels,
    required this.lat,
    required this.lon,
  });

  final int index;
  final int osmId;
  final String name;
  final String kind;
  final int areaM2;
  final String street;
  final int levels;
  final double lat;
  final double lon;

  String get id => 'osm_$osmId';
  String get kindLabel => osmBuildingKindLabel(kind);
  String get displayName => name.isNotEmpty ? name : _generatedBuildingName(this);
  int get priceKurus => OsmBuildingMath.priceKurus(areaM2: areaM2, kind: kind);
}

const List<String> _buildingNamePrefixes = [
  'Manolya', 'Zeytin', 'Güneş', 'Çınar', 'Palmiye', 'Deniz', 'Yıldız', 'Bahar',
  'Lale', 'İnci', 'Marmara', 'Boğaz', 'Moda', 'Sahil', 'Park', 'Yeşil',
  'Mavi', 'Altın', 'Gümüş', 'Karanfil', 'Papatya', 'Menekşe', 'Yasemin', 'Çamlıca',
  'Fener', 'Dalga', 'Rüzgâr', 'Bulut', 'Güven', 'Umut', 'Kavak', 'Ihlamur',
  'Sardunya', 'Leylak', 'Gelincik', 'Nergis', 'Sümbül', 'Şeftali', 'Kiraz', 'Mandalina',
  'Defne', 'Servi', 'Akasya', 'Begonvil',
];

String _generatedBuildingName(_MapBuilding b) {
  final h = ((b.osmId.abs() * 2654435761) + b.index * 7919) & 0x7fffffff;
  final prefix = _buildingNamePrefixes[h % _buildingNamePrefixes.length];
  String suffix;
  switch (b.kind) {
    case 'house':
    case 'detached':
      suffix = 'Evi';
    case 'apartments':
    case 'residential':
    case 'dormitory':
    case 'yes':
      suffix = const ['Apartmanı', 'Sitesi', 'Konakları', 'Rezidansı'][h ~/ 7 % 4];
    case 'commercial':
    case 'office':
      suffix = const ['İş Merkezi', 'Plaza', 'Ticaret Merkezi'][h ~/ 7 % 3];
    case 'retail':
    case 'shop':
    case 'mall':
      suffix = 'Mağazası';
    case 'hotel':
      suffix = 'Oteli';
    case 'industrial':
    case 'service':
      suffix = 'Atölyesi';
    case 'warehouse':
      suffix = 'Deposu';
    case 'school':
    case 'kindergarten':
      suffix = 'Okulu';
    case 'university':
    case 'college':
      suffix = 'Yerleşkesi';
    case 'hospital':
      suffix = 'Hastanesi';
    case 'mosque':
      suffix = 'Camii';
    case 'church':
      suffix = 'Kilisesi';
    case 'train_station':
    case 'transportation':
      suffix = 'İstasyonu';
    case 'construction':
      suffix = 'Şantiyesi';
    case 'carport':
    case 'parking':
      suffix = 'Otoparkı';
    default:
      suffix = 'Binası';
  }
  if (b.street.isNotEmpty) {
    final streetName = b.street.split(' No:').first.trim();
    if (streetName.isNotEmpty) return '$streetName $prefix $suffix';
  }
  return '$prefix $suffix';
}

String osmBuildingKindLabel(String kind) {
  switch (kind) {
    case 'apartments':
      return 'Apartman';
    case 'house':
    case 'detached':
      return 'Müstakil ev';
    case 'residential':
      return 'Konut';
    case 'dormitory':
      return 'Yurt';
    case 'commercial':
      return 'Ticari bina';
    case 'retail':
      return 'Mağaza';
    case 'office':
      return 'Ofis';
    case 'hotel':
      return 'Otel';
    case 'industrial':
      return 'Sanayi binası';
    case 'warehouse':
      return 'Depo';
    case 'school':
      return 'Okul';
    case 'university':
    case 'college':
      return 'Üniversite';
    case 'kindergarten':
      return 'Anaokulu';
    case 'hospital':
      return 'Hastane';
    case 'mosque':
      return 'Cami';
    case 'church':
      return 'Kilise';
    case 'train_station':
    case 'transportation':
      return 'İstasyon';
    case 'public':
    case 'government':
      return 'Kamu binası';
    case 'construction':
      return 'İnşaat';
    case 'roof':
      return 'Çatı';
    case 'carport':
    case 'parking':
      return 'Otopark';
    case 'shed':
      return 'Kulübe';
    case 'service':
      return 'Hizmet binası';
    case 'yes':
      return 'Bina';
    default:
      return 'Bina';
  }
}

/// Ham harita verisinin bellekte sıkıştırılmış hali. JSON'daki büyük
/// listeler çözüldükten sonra koordinatlar `Float32List` içine kopyalanır ve
/// ham ağaç serbest bırakılır.
class _MapSource {
  _MapSource({
    required this.bounds,
    required this.districts,
    required this.buildings,
    required this.buildingCoords,
    required this.buildingOffsets,
    required this.roadCoords,
    required this.roadOffsets,
    required this.roadClasses,
  });

  final List<dynamic> bounds;
  final List<dynamic> districts;
  final List<_MapBuilding> buildings;
  final Float32List buildingCoords;
  final Int32List buildingOffsets;
  final Float32List roadCoords;
  final Int32List roadOffsets;
  final Uint8List roadClasses;

  factory _MapSource.fromMap(Map<String, dynamic> map) {
    final rawBuildings = (map['buildings'] as List?) ?? const [];
    final rawMeta = (map['buildingMeta'] as List?) ?? const [];
    var totalPoints = 0;
    for (final b in rawBuildings) {
      totalPoints += (b as List).length ~/ 2;
    }
    final bCoords = Float32List(totalPoints * 2);
    final bOffsets = Int32List(rawBuildings.length + 1);
    final buildings = <_MapBuilding>[];
    var bp = 0;
    for (var i = 0; i < rawBuildings.length; i++) {
      bOffsets[i] = bp;
      final b = rawBuildings[i] as List;
      final n = b.length ~/ 2;
      var lonSum = 0.0;
      var latSum = 0.0;
      for (var j = 0; j < n; j++) {
        final lon = (b[j * 2] as num).toDouble();
        final lat = (b[j * 2 + 1] as num).toDouble();
        bCoords[bp * 2 + j * 2] = lon;
        bCoords[bp * 2 + j * 2 + 1] = lat;
        lonSum += lon;
        latSum += lat;
      }
      final meta = i < rawMeta.length ? rawMeta[i] as List : null;
      final osmId = meta != null && meta.isNotEmpty ? (meta[0] as num).toInt() : 1000000 + i;
      final name = meta != null && meta.length > 1 ? '${meta[1]}' : '';
      final kind = meta != null && meta.length > 2 ? '${meta[2]}' : 'yes';
      final area = meta != null && meta.length > 3 ? (meta[3] as num).toInt() : 0;
      final street = meta != null && meta.length > 4 ? '${meta[4]}' : '';
      final levels = meta != null && meta.length > 5 ? (meta[5] as num).toInt() : 0;
      buildings.add(_MapBuilding(
        index: i,
        osmId: osmId,
        name: name,
        kind: kind,
        areaM2: area,
        street: street,
        levels: levels,
        lat: n > 0 ? latSum / n : 0,
        lon: n > 0 ? lonSum / n : 0,
      ));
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
      buildings: buildings,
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
    required this.bldBounds,
    required this.bldCentroidXY,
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
  // Bina başına sahne koordinatında sınır kutusu (4) ve merkez (2).
  final Float32List bldBounds;
  final Float32List bldCentroidXY;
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
    final nBuildings = src.buildingOffsets.length - 1;
    final bldBounds = Float32List(nBuildings * 4);
    final bldCentroidXY = Float32List(nBuildings * 2);
    final base = Path();
    final side = Path();
    final roof = Path();
    final coarseBase = Path();
    final coarseSide = Path();
    final coarseRoof = Path();

    for (var i = 0; i < nBuildings; i++) {
      final start = src.buildingOffsets[i];
      final end = src.buildingOffsets[i + 1];
      if (end - start < 3) continue;
      var minX = double.infinity, maxX = -double.infinity;
      var minY = double.infinity, maxY = -double.infinity;
      var sumX = 0.0, sumY = 0.0;
      for (var k = start; k < end; k++) {
        final lon = src.buildingCoords[k * 2];
        final lat = src.buildingCoords[k * 2 + 1];
        final o = proj.project(lon, lat);
        bldXY[k * 2] = o.dx;
        bldXY[k * 2 + 1] = o.dy;
        sumX += o.dx;
        sumY += o.dy;
        if (o.dx < minX) minX = o.dx;
        if (o.dx > maxX) maxX = o.dx;
        if (o.dy < minY) minY = o.dy;
        if (o.dy > maxY) maxY = o.dy;
      }
      bldBounds[i * 4] = minX;
      bldBounds[i * 4 + 1] = minY;
      bldBounds[i * 4 + 2] = maxX;
      bldBounds[i * 4 + 3] = maxY;
      final count = end - start;
      bldCentroidXY[i * 2] = sumX / count;
      bldCentroidXY[i * 2 + 1] = sumY / count;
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
      bldBounds: bldBounds,
      bldCentroidXY: bldCentroidXY,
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

  /// Bir noktanın bina ayak izinin içinde olup olmadığını (ışın atma) döndürür.
  bool containsBuildingPoint(int buildingIndex, Offset point) {
    final start = bldOffsets[buildingIndex];
    final end = bldOffsets[buildingIndex + 1];
    if (end - start < 3) return false;
    var inside = false;
    var j = end - 1;
    for (var k = start; k < end; k++) {
      final xi = bldXY[k * 2];
      final yi = bldXY[k * 2 + 1];
      final xj = bldXY[j * 2];
      final yj = bldXY[j * 2 + 1];
      if (((yi > point.dy) != (yj > point.dy)) && (point.dx < (xj - xi) * (point.dy - yi) / (yj - yi) + xi)) {
        inside = !inside;
      }
      j = k;
    }
    return inside;
  }

  /// Görünür karedeki karolarda bulunan bina indeksleri.
  List<int> visibleBuildingIndices(Rect sceneRect) {
    final result = <int>[];
    final minTx = ((sceneRect.left - _mapTileSize) / _mapTileSize).floor().clamp(0, cols - 1);
    final maxTx = ((sceneRect.right + _mapTileSize) / _mapTileSize).floor().clamp(0, cols - 1);
    final minTy = ((sceneRect.top - _mapTileSize) / _mapTileSize).floor().clamp(0, rows - 1);
    final maxTy = ((sceneRect.bottom + _mapTileSize) / _mapTileSize).floor().clamp(0, rows - 1);
    for (var ty = minTy; ty <= maxTy; ty++) {
      for (var tx = minTx; tx <= maxTx; tx++) {
        final list = buildingTiles[ty * cols + tx];
        if (list != null) result.addAll(list);
      }
    }
    return result;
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

class _MapPlace {
  const _MapPlace({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.lat,
    required this.lon,
    required this.isBuilding,
    required this.icon,
    required this.color,
  });

  final String id;
  final String name;
  final String subtitle;
  final double lat;
  final double lon;
  final bool isBuilding;
  final IconData icon;
  final Color color;
}

IconData _poiIcon(String category) {
  switch (category) {
    case 'metro':
      return Icons.directions_transit_rounded;
    case 'bus':
      return Icons.directions_bus_rounded;
    case 'ferry':
      return Icons.directions_boat_rounded;
    case 'park':
      return Icons.park_rounded;
    case 'bank':
      return Icons.account_balance_rounded;
    case 'food':
      return Icons.restaurant_rounded;
    case 'market':
      return Icons.storefront_rounded;
    case 'pharmacy':
      return Icons.local_pharmacy_rounded;
    case 'fuel':
      return Icons.local_gas_station_rounded;
    case 'shop':
      return Icons.shopping_bag_rounded;
    case 'taxi':
      return Icons.local_taxi_rounded;
    case 'industry':
      return Icons.factory_rounded;
    case 'avm':
      return Icons.shopping_cart_rounded;
    default:
      return Icons.place_rounded;
  }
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

IconData _osmBuildingIcon(String kind) {
  switch (kind) {
    case 'apartments':
    case 'residential':
    case 'dormitory':
      return Icons.apartment_rounded;
    case 'house':
    case 'detached':
      return Icons.home_rounded;
    case 'commercial':
    case 'retail':
    case 'shop':
    case 'mall':
      return Icons.storefront_rounded;
    case 'office':
      return Icons.business_rounded;
    case 'hotel':
      return Icons.hotel_rounded;
    case 'industrial':
    case 'warehouse':
      return Icons.factory_rounded;
    case 'school':
    case 'university':
    case 'college':
    case 'kindergarten':
      return Icons.school_rounded;
    case 'hospital':
      return Icons.local_hospital_rounded;
    case 'mosque':
    case 'church':
    case 'synagogue':
      return Icons.account_balance_rounded;
    case 'train_station':
    case 'transportation':
      return Icons.train_rounded;
    case 'construction':
      return Icons.construction_rounded;
    case 'carport':
    case 'parking':
      return Icons.local_parking_rounded;
    default:
      return Icons.home_work_rounded;
  }
}

Color _osmBuildingColor(String kind) {
  switch (kind) {
    case 'commercial':
    case 'retail':
    case 'shop':
    case 'mall':
      return const Color(0xFF7A4FD0);
    case 'office':
      return const Color(0xFF2F6FED);
    case 'hotel':
      return const Color(0xFFD9534F);
    case 'industrial':
    case 'warehouse':
      return const Color(0xFF8A6A4F);
    case 'school':
    case 'university':
    case 'college':
    case 'kindergarten':
      return const Color(0xFF3FA35A);
    case 'hospital':
      return const Color(0xFFD9534F);
    case 'mosque':
    case 'church':
    case 'synagogue':
      return const Color(0xFF1C8F7A);
    case 'train_station':
    case 'transportation':
      return const Color(0xFF3A6FA8);
    case 'construction':
      return const Color(0xFFB85A16);
    case 'apartments':
    case 'residential':
    case 'dormitory':
      return const Color(0xFFE07A3F);
    default:
      return const Color(0xFF6E7B6E);
  }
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

class _HaritaAppScreenState extends ConsumerState<HaritaAppScreen> with TickerProviderStateMixin {
  final TransformationController _transform = TransformationController();
  final ValueNotifier<int> _mapRepaint = ValueNotifier<int>(0);
  final ValueNotifier<int> _travelRepaint = ValueNotifier<int>(0);
  final ValueNotifier<double> _tiltNotifier = ValueNotifier<double>(0);
  AnimationController? _tiltAnim;
  double _tiltFrom = 0;
  double _tiltTo = 0;
  bool _follow3D = false;
  late final Ticker _travelTicker;
  Duration _lastTravelElapsed = Duration.zero;
  double _travelRemainingSeconds = 0;
  String? _travelAnimKey;
  MapRouteState? _travelRoute;
  RoutePath? _travelPath;
  bool _arrived = false;
  String? _arrivedName;
  bool _finishScheduled = false;
  bool _travelViewApplied = false;
  MapOpenTarget? _pendingMapTarget;
  AnimationController? _zoomAnim;
  Matrix4Tween? _zoomTween;
  Matrix4? _zoomTarget;
  _MapSource? _source;
  List<dynamic>? _bounds;
  RouteGraph? _routeGraph;
  RoutePath? _route;
  List<_MapPoi> _pois = const [];
  BuildingDef? _selected;
  _MapBuilding? _selectedOsm;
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
  double _gestureStartScale = 1;
  double _gestureStartRotation = 0;
  Offset _gestureStartFocalScene = Offset.zero;

  static const _storeLon = 29.0300;
  static const _storeLat = 40.9900;
  static const _minScale = 1.0;
  double _maxScale = 292.5;
  static const _zoomStep = 2.0;

  /// Haritanın açılış, konum ve yolculuk yakınlaştırması.
  static const double _travelZoom = 20.0;

  /// 3B takip görünümündeki en yüksek eğim (dikeyden 52°).
  static const double _tiltMaxRad = 52 * math.pi / 180;

  @override
  void initState() {
    super.initState();
    _travelTicker = createTicker(_onTravelTick);
    _pendingMapTarget = OsRouter.takePendingMapTarget();
    _transform.addListener(_onTransformChanged);
    ref.listenManual<AsyncValue<GameSession?>>(gameSessionProvider, (prev, next) {
      final session = next.valueOrNull;
      if (session == null) return;
      final action = session.state.time.activeActionId;
      final wasTraveling = _lastActionId?.startsWith('travel:') ?? false;
      _lastActionId = action;
      // Yolculuk bitişi _finishTravelAnimation ile karşılanır: animasyon
      // hedefe ulaştıktan sonra "Vardın" kartı gösterilir ve onay beklenir.
      if (wasTraveling && action != null && mounted) {
        // Yolculuk sürerken rota kartı açık kalır.
      }
    });
    _load();
  }

  @override
  void dispose() {
    _travelTicker.dispose();
    _transform.removeListener(_onTransformChanged);
    _zoomAnim?.dispose();
    _tiltAnim?.dispose();
    _tiltNotifier.dispose();
    _mapRepaint.dispose();
    _travelRepaint.dispose();
    _transform.dispose();
    super.dispose();
  }

  /// 3B takip görünümünün perspektif katmanı: haritayı ekran merkezini sabit
  /// tutacak biçimde yatay eksende eğer, uzak kısmı küçültüp yakın kısmı
  /// büyüterek derinlik verir.
  Matrix4 _viewMatrix(Size size) {
    final tilt = _tiltNotifier.value;
    if (tilt.abs() < 0.0001 || size.width <= 0 || size.height <= 0) return Matrix4.identity();
    final cx = size.width / 2;
    final cy = size.height / 2;
    final p = 1 / (size.height * 1.15);
    return Matrix4.identity()
      ..translateByDouble(cx, cy, 0, 1)
      ..setEntry(3, 2, p)
      ..rotateX(-tilt)
      ..translateByDouble(-cx, -cy, 0, 1);
  }

  Matrix4 _effectiveMatrix() => _viewMatrix(_mapSize) * _transform.value;

  /// Ekran noktasını eğim öncesi düzlem koordinatına çevirir; böylece
  /// yakınlaştırma, kaydırma ve dokunma hesapları eğimden bağımsız kalır.
  Offset _toFlat(Offset screenPoint) {
    final size = _mapSize;
    if (size == Size.zero || _tiltNotifier.value.abs() < 0.0001) return screenPoint;
    final inverse = Matrix4.copy(_viewMatrix(size))..invert();
    return MatrixUtils.transformPoint(inverse, screenPoint);
  }

  Offset _sceneFromScreen(Offset screenPoint) {
    final inverse = Matrix4.copy(_transform.value)..invert();
    return MatrixUtils.transformPoint(inverse, _toFlat(screenPoint));
  }

  /// Odak noktasının ekrandaki yeri: 3B takip görünümünde oyuncu alt-orta
  /// bölgede durur, böylece önündeki yol daha rahat görünür.
  Offset _focusScreenPoint(Size size) {
    if (_follow3D) return Offset(size.width / 2, size.height * 0.62);
    return Offset(size.width / 2, size.height / 2);
  }

  void _toggleFollow3D() {
    final next = !_follow3D;
    setState(() => _follow3D = next);
    _animateTilt(next ? _tiltMaxRad : 0);
    if (next) _alignHeadingToRoute();
  }

  void _animateTilt(double target) {
    _tiltFrom = _tiltNotifier.value;
    _tiltTo = target;
    if ((_tiltFrom - _tiltTo).abs() < 0.0001) {
      _tiltNotifier.value = target;
      _forceMapRepaint();
      return;
    }
    final anim = _tiltAnim ??= AnimationController(vsync: this, duration: const Duration(milliseconds: 320));
    anim
      ..removeListener(_applyTilt)
      ..addListener(_applyTilt)
      ..forward(from: 0);
  }

  void _applyTilt() {
    final anim = _tiltAnim;
    if (anim == null) return;
    final t = Curves.easeOutCubic.transform(anim.value);
    _tiltNotifier.value = _tiltFrom + (_tiltTo - _tiltFrom) * t;
    _forceMapRepaint();
  }

  /// Takip görünümüne geçerken rota varsa haritayı gidilen yöne çevirir.
  void _alignHeadingToRoute() {
    final route = _travelRoute;
    final path = _travelPath;
    final bounds = _bounds;
    if (route == null || path == null || bounds == null || _mapSize == Size.zero) return;
    final totalSeconds = route.durationMinutes * 60;
    final progress = totalSeconds > 0 ? (1 - _travelRemainingSeconds / totalSeconds).clamp(0.0, 1.0) : 1.0;
    final rotation = _followHeadingRotation(route, path, progress);
    final pos = _pointAlongRoute(route, path, progress);
    final proj = _MapProjection(bounds, _mapSize);
    final scene = proj.project(pos.$2, pos.$1);
    final anchor = _toFlat(_focusScreenPoint(_mapSize));
    final scale = _transform.value.getMaxScaleOnAxis().clamp(_minScale, _maxScale);
    _animateTo(_clampMatrix(_similarityMatrix(
      scale: scale,
      rotation: rotation,
      scenePoint: scene,
      screenPoint: anchor,
    )));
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
    final current = base.getMaxScaleOnAxis();
    final next = (current * factor).clamp(_minScale, _maxScale);
    final rotation = _matrixRotation(base);
    final flat = _toFlat(focal);
    final inverse = Matrix4.copy(base)..invert();
    final scene = MatrixUtils.transformPoint(inverse, flat);
    return _clampMatrix(_similarityMatrix(
      scale: next,
      rotation: rotation,
      scenePoint: scene,
      screenPoint: flat,
    ));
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
      final rawBytes = await rootBundle.load('assets/map/kadikoy_map.json.gz');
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
      final rawBounds = (map['bounds'] as List).cast<num>();
      final minLon = rawBounds[0].toDouble();
      final minLat = rawBounds[1].toDouble();
      final maxLon = rawBounds[2].toDouble();
      final maxLat = rawBounds[3].toDouble();
      // Sentetik POI'ler yalnızca haritanın kapsadığı ilçe sınırlarındaysa eklenir.
      pois.addAll(_syntheticPois.where((p) => p.lon >= minLon && p.lon <= maxLon && p.lat >= minLat && p.lat <= maxLat));
      final source = _MapSource.fromMap(map);
      if (!mounted) return;
      setState(() {
        _source = source;
        _bounds = source.bounds;
        _pois = pois;
      });
      // İlk açılışta harita 20× ile oyuncuya (veya bekleyen harita hedefine) odaklanır.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final pending = _pendingMapTarget;
        if (pending != null) {
          _pendingMapTarget = null;
          _setRoute(_PlaceTarget(id: pending.id, name: pending.name, lat: pending.lat, lon: pending.lon, isBuilding: pending.isBuilding));
          _focusOnPoint(pending.lat, pending.lon, scale: _travelZoom, animate: false);
        } else {
          _focusOnPlayer(animate: false);
        }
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

  /// Oyuncunun bulunduğu yere odaklar. İlk açılış 20×; konum butonu mevcut
  /// zoom'u (en az 20×) ve dönüşü korur.
  void _focusOnPlayer({bool animate = true}) {
    final bounds = _bounds;
    if (bounds == null || _mapSize == Size.zero) return;
    final session = ref.read(gameSessionProvider).valueOrNull ?? widget.session;
    final wm = session.state.worldMap;
    final current = _zoomTarget ?? _transform.value;
    final currentScale = current.getMaxScaleOnAxis();
    final scale = animate
        ? (currentScale < _travelZoom ? _travelZoom : currentScale.clamp(_travelZoom, _maxScale))
        : _travelZoom;
    _restoreActiveRoute();
    final active = wm.activeRoute;
    double? rotation;
    if (_follow3D && active != null && (session.state.time.activeActionId?.startsWith('travel:') ?? false)) {
      final path = _activePathFor(active);
      if (path != null) {
        final totalSeconds = active.durationMinutes * 60;
        final remaining = session.state.time.actionRemainingGameSeconds.toDouble();
        final progress = totalSeconds > 0 ? (1 - remaining / totalSeconds).clamp(0.0, 1.0) : 0.0;
        rotation = _followHeadingRotation(active, path, progress);
      }
    }
    _focusOnPoint(wm.lat, wm.lon, scale: scale, animate: animate, rotation: rotation);
  }

  /// Verilen koordinatı ekranın merkezine (3B takipte alt-ortaya) odaklar.
  void _focusOnPoint(double lat, double lon, {double? scale, bool animate = true, double? rotation}) {
    final bounds = _bounds;
    if (bounds == null || _mapSize == Size.zero) return;
    final proj = _MapProjection(bounds, _mapSize);
    final p = proj.project(lon, lat);
    final current = _zoomTarget ?? _transform.value;
    final currentScale = current.getMaxScaleOnAxis();
    final nextScale = (scale ?? currentScale).clamp(_minScale, _maxScale);
    final rot = rotation ?? (animate ? _matrixRotation(current) : 0.0);
    final anchor = _toFlat(_focusScreenPoint(_mapSize));
    final m = _clampMatrix(_similarityMatrix(
      scale: nextScale,
      rotation: rot,
      scenePoint: p,
      screenPoint: anchor,
    ));
    if (animate) {
      _animateTo(m);
    } else {
      _transform.value = m;
      _forceMapRepaint();
    }
  }

  /// Yolculuk başladığında haritayı oyuncuya 20× yakınlaştırır.
  void _focusOnTravel({bool animate = true}) {
    final bounds = _bounds;
    if (bounds == null || _mapSize == Size.zero) return;
    final session = ref.read(gameSessionProvider).valueOrNull ?? widget.session;
    final route = session.state.worldMap.activeRoute;
    final lat = route?.fromLat ?? session.state.worldMap.lat;
    final lon = route?.fromLon ?? session.state.worldMap.lon;
    double? rotation;
    if (_follow3D && route != null) {
      final path = _travelPath ?? _activePathFor(route);
      if (path != null) {
        final totalSeconds = route.durationMinutes * 60;
        final progress = totalSeconds > 0 ? (1 - _travelRemainingSeconds / totalSeconds).clamp(0.0, 1.0) : 0.0;
        rotation = _followHeadingRotation(route, path, progress);
      }
    }
    _focusOnPoint(lat, lon, scale: _travelZoom, animate: animate, rotation: rotation);
  }

  /// Rotanın [progress] noktasındaki ilerleme yönünü ekranın yukarısına
  /// getirecek harita dönüşünü hesaplar (3B takip / kuzeyden bağımsız mod).
  double _followHeadingRotation(MapRouteState route, RoutePath path, double progress) {
    final bounds = _bounds;
    if (bounds == null || _mapSize == Size.zero) return _matrixRotation(_transform.value);
    final proj = _MapProjection(bounds, _mapSize);
    var a = _pointAlongRoute(route, path, progress);
    var b = _pointAlongRoute(route, path, math.min(1.0, progress + 0.01));
    var p1 = proj.project(a.$2, a.$1);
    var p2 = proj.project(b.$2, b.$1);
    var dx = p2.dx - p1.dx;
    var dy = p2.dy - p1.dy;
    if (dx * dx + dy * dy < 1e-9) {
      // Rota sonuna yakınken son parçanın yönünü koru.
      a = _pointAlongRoute(route, path, math.max(0.0, progress - 0.01));
      b = _pointAlongRoute(route, path, progress);
      p1 = proj.project(a.$2, a.$1);
      p2 = proj.project(b.$2, b.$1);
      dx = p2.dx - p1.dx;
      dy = p2.dy - p1.dy;
      if (dx * dx + dy * dy < 1e-9) return _matrixRotation(_transform.value);
    }
    return -math.pi / 2 - math.atan2(dy, dx);
  }

  double _lerpAngle(double from, double to, double t) {
    var diff = (to - from) % (2 * math.pi);
    if (diff > math.pi) diff -= 2 * math.pi;
    return from + diff * t;
  }

  /// Yolculuk boyunca harita oyuncuyu 20× ile takip eder ve rota üzerindeki
  /// konumu akıcı biçimde ilerletir.
  void _onTravelTick(Duration elapsed) {
    final route = _travelRoute;
    if (route == null) return;
    final dt = (elapsed - _lastTravelElapsed).inMicroseconds / 1e6;
    _lastTravelElapsed = elapsed;
    if (dt <= 0) return;
    _travelRemainingSeconds = math.max(0.0, _travelRemainingSeconds - dt * TimeCommands.travelSpeed);
    final path = _travelPath;
    final bounds = _bounds;
    if (path != null && bounds != null && _mapSize != Size.zero && !(_zoomAnim?.isAnimating ?? false)) {
      final totalSeconds = route.durationMinutes * 60;
      final progress = totalSeconds > 0 ? (1 - _travelRemainingSeconds / totalSeconds).clamp(0.0, 1.0) : 1.0;
      final pos = _pointAlongRoute(route, path, progress);
      final proj = _MapProjection(bounds, _mapSize);
      final scene = proj.project(pos.$2, pos.$1);
      var rotation = _matrixRotation(_transform.value);
      if (_follow3D) {
        final targetRotation = _followHeadingRotation(route, path, progress);
        final t = (1 - math.exp(-dt * 9)).clamp(0.0, 1.0);
        rotation = _lerpAngle(rotation, targetRotation, t);
      }
      final anchor = _toFlat(_focusScreenPoint(_mapSize));
      final m = _clampMatrix(_similarityMatrix(
        scale: _travelZoom,
        rotation: rotation,
        scenePoint: scene,
        screenPoint: anchor,
      ));
      _transform.value = m;
    }
    _travelRepaint.value++;
    if (_travelRemainingSeconds <= 0) {
      _travelTicker.stop();
      final session = ref.read(gameSessionProvider).valueOrNull ?? widget.session;
      final stillTraveling = session.state.worldMap.activeRoute != null &&
          (session.state.time.activeActionId?.startsWith('travel:') ?? false);
      if (!stillTraveling) _finishTravelAnimation();
    }
  }

  /// Yolculuk animasyonu hedefe ulaştıktan sonra "Vardın" kartını gösterir.
  void _finishTravelAnimation() {
    if (_finishScheduled) return;
    _finishScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _finishScheduled = false;
      if (!mounted || _travelRoute == null) return;
      final name = _travelRoute!.targetName;
      setState(() {
        _travelTicker.stop();
        _travelRoute = null;
        _travelPath = null;
        _travelAnimKey = null;
        _travelViewApplied = false;
        _route = null;
        _transitBoard = null;
        _transitAlight = null;
        if (_routeTarget != null && _routeTarget!.name == name) {
          _arrived = true;
          _arrivedName = name;
        }
      });
    });
  }

  void _resetView() {
    _zoomTarget = null;
    _animateTo(Matrix4.identity());
  }

  /// Verilen ölçek ve dönüşle, [scenePoint] sahne noktasını [screenPoint]
  /// ekran noktasına oturtan benzerlik matrisini kurar.
  Matrix4 _similarityMatrix({
    required double scale,
    required double rotation,
    required Offset scenePoint,
    required Offset screenPoint,
  }) {
    final cosR = math.cos(rotation);
    final sinR = math.sin(rotation);
    final a = scale * cosR;
    final b = -scale * sinR;
    final c = scale * sinR;
    final d = scale * cosR;
    final tx = screenPoint.dx - (a * scenePoint.dx + b * scenePoint.dy);
    final ty = screenPoint.dy - (c * scenePoint.dx + d * scenePoint.dy);
    return Matrix4.identity()
      ..setEntry(0, 0, a)
      ..setEntry(0, 1, b)
      ..setEntry(0, 3, tx)
      ..setEntry(1, 0, c)
      ..setEntry(1, 1, d)
      ..setEntry(1, 3, ty);
  }

  double _matrixRotation(Matrix4 m) => math.atan2(m.entry(1, 0), m.entry(0, 0));

  /// Görünüm merkezinin harita dışına kaymasını engeller; dönüşü korur.
  Matrix4 _clampMatrix(Matrix4 m) {
    if (_mapSize == Size.zero) return m;
    final scale = m.getMaxScaleOnAxis();
    final rotation = _matrixRotation(m);
    if ((scale - _minScale).abs() < 0.01 && rotation.abs() < 0.01) {
      return Matrix4.identity();
    }
    final center = Offset(_mapSize.width / 2, _mapSize.height / 2);
    final inverse = Matrix4.copy(m)..invert();
    final scene = MatrixUtils.transformPoint(inverse, center);
    final cx = scene.dx.clamp(0.0, _mapSize.width);
    final cy = scene.dy.clamp(0.0, _mapSize.height);
    if ((cx - scene.dx).abs() < 0.001 && (cy - scene.dy).abs() < 0.001) return m;
    final mapped = MatrixUtils.transformPoint(m, Offset(cx, cy));
    final dx = center.dx - mapped.dx;
    final dy = center.dy - mapped.dy;
    return Matrix4.copy(m)
      ..setEntry(0, 3, m.entry(0, 3) + dx)
      ..setEntry(1, 3, m.entry(1, 3) + dy);
  }

  void _onScaleStart(ScaleStartDetails details) {
    _zoomAnim?.stop();
    _zoomTarget = null;
    final m = _transform.value;
    final inverse = Matrix4.copy(m)..invert();
    _gestureStartFocalScene = MatrixUtils.transformPoint(inverse, _toFlat(details.localFocalPoint));
    _gestureStartScale = m.getMaxScaleOnAxis();
    _gestureStartRotation = _matrixRotation(m);
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    final scale = (_gestureStartScale * details.scale).clamp(_minScale, _maxScale);
    final rotation = _gestureStartRotation + details.rotation;
    final m = _similarityMatrix(
      scale: scale,
      rotation: rotation,
      scenePoint: _gestureStartFocalScene,
      screenPoint: _toFlat(details.localFocalPoint),
    );
    _transform.value = _clampMatrix(m);
  }

  void _onScaleEnd(ScaleEndDetails details) {
    _forceMapRepaint();
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is PointerScrollEvent) {
      final factor = math.exp(-event.scrollDelta.dy / 240);
      if ((factor - 1).abs() < 0.001) return;
      _zoomBy(factor, focal: event.localPosition);
    } else if (event is PointerScaleEvent) {
      if ((event.scale - 1).abs() < 0.001) return;
      _zoomBy(event.scale, focal: event.localPosition);
    }
  }

  /// Haritayı görünüm merkezi etrafında [radians] kadar döndürür.
  void _rotateBy(double radians) {
    final size = _mapSize;
    if (size == Size.zero) return;
    final base = _zoomTarget ?? _transform.value;
    final scale = base.getMaxScaleOnAxis();
    final rotation = _matrixRotation(base) + radians;
    final center = _toFlat(Offset(size.width / 2, size.height / 2));
    final inverse = Matrix4.copy(base)..invert();
    final scene = MatrixUtils.transformPoint(inverse, center);
    _animateTo(_clampMatrix(_similarityMatrix(
      scale: scale,
      rotation: rotation,
      scenePoint: scene,
      screenPoint: center,
    )));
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
      _selectedOsm = null;
      _travelMode = 'walk';
      _paymentMethod = MapCommands.payCash;
      _arrived = false;
      _arrivedName = null;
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

  /// Sol menü için gidilebilecek yerler: mağaza, iş yeri, Sahibinden
  /// konumları ve oyuncuya en yakın POI'ler; mesafeye göre sıralı.
  List<_MapPlace> _placesFor(GameSession session) {
    final state = session.state;
    final content = session.content;
    final wm = state.worldMap;
    double dist(double lat, double lon) => MapTravelMath.distanceKm(wm.lat, wm.lon, lat, lon);
    final places = <_MapPlace>[
      _MapPlace(
        id: 'store',
        name: state.store.name.isEmpty ? 'Mağazam' : state.store.name,
        subtitle: 'Mağazam · ${dist(_storeLat, _storeLon).toStringAsFixed(1)} km',
        lat: _storeLat,
        lon: _storeLon,
        isBuilding: true,
        icon: Icons.storefront_rounded,
        color: const Color(0xFF2F6FED),
      ),
    ];
    final jobId = state.career.employedJobId;
    if (jobId != null) {
      final job = content.jobsById[jobId];
      if (job != null) {
        places.add(_MapPlace(
          id: 'workplace_${job.id}',
          name: job.workplaceName,
          subtitle: 'İş yerim · ${dist(job.workplaceLat, job.workplaceLon).toStringAsFixed(1)} km',
          lat: job.workplaceLat,
          lon: job.workplaceLon,
          isBuilding: false,
          icon: Icons.work_rounded,
          color: const Color(0xFF0F766E),
        ));
      }
    }
    for (final property in content.properties) {
      final location = content.locationsById[property.locationId];
      if (location == null) continue;
      places.add(_MapPlace(
        id: 'property_${property.id}',
        name: property.name,
        subtitle: '${property.isForSale ? 'Satılık' : 'Kiralık'} · ${dist(location.lat, location.lon).toStringAsFixed(1)} km',
        lat: location.lat,
        lon: location.lon,
        isBuilding: false,
        icon: Icons.home_work_rounded,
        color: const Color(0xFFB08600),
      ));
    }
    final sortedPois = [..._pois]..sort((a, b) => dist(a.lat, a.lon).compareTo(dist(b.lat, b.lon)));
    for (final poi in sortedPois.take(30)) {
      places.add(_MapPlace(
        id: poi.id,
        name: poi.name,
        subtitle: '${_poiLabel(poi.category)} · ${dist(poi.lat, poi.lon).toStringAsFixed(1)} km',
        lat: poi.lat,
        lon: poi.lon,
        isBuilding: false,
        icon: _poiIcon(poi.category),
        color: _poiColor(poi.category),
      ));
    }
    places.sort((a, b) => dist(a.lat, a.lon).compareTo(dist(b.lat, b.lon)));
    return places;
  }

  _MapBuilding? _hitOsmBuilding(Offset scene, double scale) {
    final geometry = _geometry;
    final source = _source;
    if (geometry == null || source == null) return null;
    final buildings = source.buildings;
    final n = buildings.length;
    if (n == 0) return null;
    final bounds = geometry.bldBounds;
    var bestIndex = -1;
    var bestArea = 1 << 60;
    // Önce dokunulan noktayı içeren ayak izi aranır (en küçük alanlısı).
    for (var i = 0; i < n; i++) {
      final b = i * 4;
      if (scene.dx < bounds[b] || scene.dx > bounds[b + 2] || scene.dy < bounds[b + 1] || scene.dy > bounds[b + 3]) {
        continue;
      }
      if (geometry.containsBuildingPoint(i, scene)) {
        final area = buildings[i].areaM2;
        if (area < bestArea) {
          bestArea = area;
          bestIndex = i;
        }
      }
    }
    if (bestIndex >= 0) return buildings[bestIndex];
    // Küçük binalarda / uzak zoom'da merkeze ekran pikseli cinsinden yakınlık.
    final maxDist = 22 / scale;
    var bestD2 = maxDist * maxDist;
    final centroids = geometry.bldCentroidXY;
    for (var i = 0; i < n; i++) {
      final dx = centroids[i * 2] - scene.dx;
      final dy = centroids[i * 2 + 1] - scene.dy;
      final d2 = dx * dx + dy * dy;
      if (d2 < bestD2) {
        bestD2 = d2;
        bestIndex = i;
      }
    }
    return bestIndex >= 0 ? buildings[bestIndex] : null;
  }

  void _onTapUp(TapUpDetails details) {
    final bounds = _bounds;
    if (bounds == null || _mapSize == Size.zero) return;
    final session = ref.read(gameSessionProvider).valueOrNull ?? widget.session;
    final scene = _sceneFromScreen(details.localPosition);
    final scale = _transform.value.getMaxScaleOnAxis();
    final proj = _MapProjection(bounds, _mapSize);
    final storePos = proj.project(_storeLon, _storeLat);
    // Dokunma yarıçapları ekran pikseli cinsindendir; sahne koordinatına
    // yakınlaştırma oranına bölünerek çevrilir.
    if ((storePos - scene).distance <= 22 / scale) {
      setState(() {
        _selected = null;
        _selectedOsm = null;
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
        _selectedOsm = null;
        _selectedPoi = null;
      });
      _showBuildingSheet(best);
      return;
    }
    _MapPoi? findPoi() {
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
      return bestPoi;
    }

    void selectPoi(_MapPoi poi) {
      setState(() {
        _selectedPoi = poi;
        _selected = null;
        _selectedOsm = null;
      });
      _showPoiSheet(poi);
    }

    void selectOsm(_MapBuilding osm) {
      setState(() {
        _selected = null;
        _selectedPoi = null;
        _selectedOsm = osm;
      });
      _showOsmBuildingSheet(osm);
    }

    // Uzak zoom'da binalar önceliklidir (POI'ler görünmez noktalar olduğundan
    // her dokunuşu kapmamalı); yakından bakışta POI'ler önce gelir, böylece
    // kafe/market/banka gibi noktalar bina içinde olsa da seçilebilir.
    if (scale >= _tilePathZoom) {
      final poi = findPoi();
      if (poi != null) {
        selectPoi(poi);
        return;
      }
      final osm = _hitOsmBuilding(scene, scale);
      if (osm != null) {
        selectOsm(osm);
        return;
      }
    } else {
      // Haritadaki herhangi bir OSM binası: ayak izine veya merkeze dokunma.
      final osm = _hitOsmBuilding(scene, scale);
      if (osm != null) {
        selectOsm(osm);
        return;
      }
      final poi = findPoi();
      if (poi != null) {
        selectPoi(poi);
        return;
      }
    }
    // Boş bir yere dokununca seçim işareti kaldırılır.
    if (_selected != null || _selectedPoi != null || _selectedOsm != null) {
      setState(() {
        _selected = null;
        _selectedPoi = null;
        _selectedOsm = null;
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
            const Text('Menü · Sipariş ~15 dk içinde hazır olur', style: TextStyle(fontSize: 11.5, color: Color(0xFF6E7B6E))),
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
                label: const Text('Uyu · sabaha kadar', style: TextStyle(fontWeight: FontWeight.w800)),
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
        final isHome = b.kind == 'ev' || b.kind == 'daire';
        final rented = !owned && session.state.worldMap.homeBuildingId == b.id;
        final isMyHome = owned || rented;
        final rent = b.effectiveMonthlyRentKurus;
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
                    if (b.monthlyRentKurus > 0 || isHome) _InfoRow(label: 'Aylık kira', value: formatMoney(rent, whole: true)),
                    _InfoRow(label: 'Konum', value: '${b.lat.toStringAsFixed(4)}, ${b.lon.toStringAsFixed(4)}'),
                  ],
                ),
              ),
              if (isMyHome) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(color: const Color(0xFFE3F4E8), borderRadius: BorderRadius.circular(12)),
                  child: Row(
                    children: [
                      const Icon(Icons.verified_rounded, size: 17, color: Color(0xFF1C8F62)),
                      const SizedBox(width: 6),
                      Text(
                        owned ? 'Bu bina senin' : 'Bu evi kiraladın',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF1C8F62)),
                      ),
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
                if (isHome) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    key: const Key('map_rent_button'),
                    onPressed: () async {
                      final result = await ref.read(gameSessionProvider.notifier).rentHome(b.id);
                      if (ctx.mounted) Navigator.of(ctx).pop();
                      if (!mounted) return;
                      showAppSnack(context, result.message, error: !result.ok);
                    },
                    icon: const Icon(Icons.key_rounded, size: 18),
                    label: Text('Kirala · ${formatMoney(rent, whole: true)} / ay', style: const TextStyle(fontWeight: FontWeight.w800)),
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                  ),
                ],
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

  Future<void> _showOsmBuildingSheet(_MapBuilding b) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final session = ref.watch(gameSessionProvider).valueOrNull ?? widget.session;
        final owned = session.state.worldMap.owns(b.id);
        final price = b.priceKurus;
        return Container(
          key: const Key('map_osm_building_sheet'),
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
                    decoration: BoxDecoration(color: _osmBuildingColor(b.kind), shape: BoxShape.circle),
                    child: Icon(_osmBuildingIcon(b.kind), size: 18, color: Colors.white),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(b.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Color(0xFF1F2A21))),
                        Text('Kadıköy · ${b.kindLabel} · ${b.areaM2} m²', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF6E7B6E))),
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
                    _InfoRow(label: 'Tür', value: b.kindLabel),
                    _InfoRow(label: 'Alan', value: '${b.areaM2} m²'),
                    if (b.levels > 0) _InfoRow(label: 'Kat sayısı', value: '${b.levels} kat'),
                    if (b.street.isNotEmpty) _InfoRow(label: 'Adres', value: b.street),
                    _InfoRow(label: 'Konum', value: '${b.lat.toStringAsFixed(5)}, ${b.lon.toStringAsFixed(5)}'),
                    if (!owned) _InfoRow(label: 'Satış fiyatı', value: formatMoney(price, whole: true)),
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
              ] else ...[
                const SizedBox(height: 10),
                FilledButton.icon(
                  key: const Key('osm_buy_button'),
                  onPressed: () async {
                    final result = await ref.read(gameSessionProvider.notifier).buyOsmBuilding(
                          buildingId: b.id,
                          name: b.displayName,
                          areaM2: b.areaM2,
                          kind: b.kind,
                        );
                    if (ctx.mounted) Navigator.of(ctx).pop();
                    if (!mounted) return;
                    showAppSnack(context, result.message, error: !result.ok);
                  },
                  icon: const Icon(Icons.shopping_cart_checkout_rounded, size: 18),
                  label: Text('Satın Al · ${formatMoney(price, whole: true)}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB85A16), foregroundColor: Colors.white, minimumSize: const Size(0, 44)),
                ),
              ],
              const SizedBox(height: 8),
              FilledButton.icon(
                key: const Key('osm_go_button'),
                onPressed: () {
                  Navigator.of(ctx).pop();
                  _setRoute(_PlaceTarget(id: b.id, name: b.displayName, lat: b.lat, lon: b.lon, isBuilding: false));
                },
                icon: const Icon(Icons.directions_walk_rounded, size: 18),
                label: const Text('Buraya Git', style: TextStyle(fontWeight: FontWeight.w800)),
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1C8F7A), foregroundColor: Colors.white, minimumSize: const Size(0, 42)),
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
    final activeRoute = wm.activeRoute;
    final activePath = activeRoute != null ? _activePathFor(activeRoute) : null;
    final traveling = activeRoute != null && activePath != null && time.activeActionId?.startsWith('travel:') == true;
    final travelKey = traveling ? '${activeRoute.targetId}:${activeRoute.startGameMinutes}' : null;
    if (traveling) {
      if (_travelAnimKey != travelKey) {
        _travelAnimKey = travelKey;
        _travelRoute = activeRoute;
        _travelPath = activePath;
        _travelRemainingSeconds = time.actionRemainingGameSeconds.toDouble();
        _lastTravelElapsed = Duration.zero;
        _travelTicker.stop();
        _travelTicker.start();
        if (!_travelViewApplied) {
          _travelViewApplied = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _focusOnTravel(animate: true);
          });
        }
      } else {
        _travelRoute = activeRoute;
        _travelPath = activePath;
        final actual = time.actionRemainingGameSeconds.toDouble();
        if ((_travelRemainingSeconds - actual).abs() > 120) _travelRemainingSeconds = actual;
      }
    } else if (_travelRoute != null) {
      // Eylem bitti ama görsel animasyon hedefe henüz ulaşmadıysa sonda
      // ışınlanmak yerine kalan yolu akıcı biçimde tamamla.
      if (_travelRemainingSeconds <= 0.01) {
        if (_travelTicker.isActive) _travelTicker.stop();
        _finishTravelAnimation();
      }
    } else {
      if (_travelTicker.isActive) _travelTicker.stop();
      _travelAnimKey = null;
      _travelPath = null;
      _travelViewApplied = false;
    }
    final places = _placesFor(session);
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
              return GestureDetector(
                key: const Key('harita_map'),
                behavior: HitTestBehavior.opaque,
                onTapUp: _onTapUp,
                onScaleStart: _onScaleStart,
                onScaleUpdate: _onScaleUpdate,
                onScaleEnd: _onScaleEnd,
                child: Listener(
                  onPointerSignal: _onPointerSignal,
                  child: ClipRect(
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: AnimatedBuilder(
                            animation: Listenable.merge([_transform, _tiltNotifier]),
                            builder: (context, child) => Transform(
                              transform: _effectiveMatrix(),
                              alignment: Alignment.topLeft,
                              transformHitTests: false,
                              child: child,
                            ),
                            child: RepaintBoundary(
                              child: SizedBox(
                                width: size.width,
                                height: size.height,
                                child: CustomPaint(
                                  painter: _MapPainter(
                                    geometry: geometry,
                                    matrixOf: _effectiveMatrix,
                                    repaint: _mapRepaint,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        // İşaretçiler, etiketler, bina ikonları ve rota; yakınlaştırmadan
                        // bağımsız olarak sabit ekran boyutunda haritanın üzerine çizilir.
                        Positioned.fill(
                          child: IgnorePointer(
                            child: AnimatedBuilder(
                              animation: Listenable.merge([_transform, _travelRepaint, _tiltNotifier]),
                              builder: (context, _) {
                                var playerLat = wm.lat;
                                var playerLon = wm.lon;
                                final visualRoute = _travelRoute ?? (traveling ? activeRoute : null);
                                final visualPath = _travelPath ?? (traveling ? activePath : null);
                                if (visualRoute != null && visualPath != null) {
                                  final totalSeconds = visualRoute.durationMinutes * 60;
                                  if (totalSeconds > 0) {
                                    final remaining = _travelAnimKey != null
                                        ? _travelRemainingSeconds
                                        : time.actionRemainingGameSeconds.toDouble();
                                    final progress = (1 - remaining / totalSeconds).clamp(0.0, 1.0);
                                    final pos = _pointAlongRoute(visualRoute, visualPath, progress);
                                    playerLat = pos.$1;
                                    playerLon = pos.$2;
                                  }
                                }
                                return CustomPaint(
                                  painter: _MapOverlayPainter(
                                    projection: proj,
                                    matrix: _effectiveMatrix(),
                                    selected: _selected,
                                    selectedOsm: _selectedOsm,
                                    selectedPoi: _selectedPoi,
                                    routeTarget: painterTarget,
                                    route: painterRoute,
                                    storeLat: _storeLat,
                                    storeLon: _storeLon,
                                    playerLat: playerLat,
                                    playerLon: playerLon,
                                    ownedIds: session.state.worldMap.ownedBuildingIds.toSet(),
                                    geometry: geometry,
                                    buildings: source.buildings,
                                    maxScale: _maxScale,
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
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
            top: 10,
            child: GestureDetector(
              key: const Key('map_tilt_chip'),
              onTap: _toggleFollow3D,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: _follow3D ? const Color(0xFF1C8F7A) : Colors.white.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(99),
                  boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 8, offset: Offset(0, 3))],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _follow3D ? Icons.navigation_rounded : Icons.view_in_ar_rounded,
                      size: 14,
                      color: _follow3D ? Colors.white : const Color(0xFF1F2A21),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _follow3D ? '3B Takip' : '2B Görünüm',
                      key: const Key('map_tilt_label'),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: _follow3D ? Colors.white : const Color(0xFF1F2A21),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 8,
            top: 54,
            child: _MapPlacesMenu(
              places: places,
              onSelected: (place) {
                _setRoute(_PlaceTarget(
                  id: place.id,
                  name: place.name,
                  lat: place.lat,
                  lon: place.lon,
                  isBuilding: place.isBuilding,
                ));
              },
            ),
          ),
          Positioned(
            right: 10,
            top: 54,
            child: Column(
              children: [
                _MapControlButton(
                  key: const Key('map_tilt'),
                  icon: _follow3D ? Icons.navigation_rounded : Icons.view_in_ar_rounded,
                  tooltip: _follow3D ? '2B görünüme dön' : '3B takip görünümü',
                  active: _follow3D,
                  onTap: _toggleFollow3D,
                ),
                const SizedBox(height: 6),
                _MapControlButton(key: const Key('map_zoom_in'), icon: Icons.add_rounded, tooltip: 'Yakınlaştır', onTap: () => _zoomBy(_zoomStep)),
                const SizedBox(height: 6),
                _MapControlButton(key: const Key('map_zoom_out'), icon: Icons.remove_rounded, tooltip: 'Uzaklaştır', onTap: () => _zoomBy(1 / _zoomStep)),
                const SizedBox(height: 6),
                _MapControlButton(key: const Key('map_rotate'), icon: Icons.rotate_right_rounded, tooltip: 'Haritayı döndür', onTap: () => _rotateBy(math.pi / 4)),
                const SizedBox(height: 6),
                _MapControlButton(key: const Key('map_locate'), icon: Icons.my_location_rounded, tooltip: 'Ortala · Konumuma git', onTap: () => _focusOnPlayer()),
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
                if (_arrived) {
                  return Container(
                    key: const Key('map_arrived_card'),
                    padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFFBFE3D2)),
                      boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 14, offset: Offset(0, 6))],
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: const BoxDecoration(color: Color(0xFFDFF3E8), shape: BoxShape.circle),
                          child: const Icon(Icons.check_rounded, color: Color(0xFF1C8F62), size: 23),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Vardın', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Color(0xFF1F2A21))),
                              const SizedBox(height: 2),
                              Text(
                                '${_arrivedName ?? b.name} hedefine ulaştın.',
                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF5E6B62)),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          key: const Key('map_arrived_ok'),
                          onPressed: () => setState(() {
                            _arrived = false;
                            _arrivedName = null;
                            _routeTarget = null;
                            _route = null;
                          }),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF1C8F7A),
                            foregroundColor: Colors.white,
                            minimumSize: const Size(0, 42),
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          child: const Text('Tamam', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                        ),
                      ],
                    ),
                  );
                }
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
                              inAction ? '${b.name} yolunda · kalan ${time.remainingActionLabel}' : '${b.name} yolunda',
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
                                _arrived = false;
                                _arrivedName = null;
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
                                        _selectedOsm = null;
                                        _selectedPoi = null;
                                      });
                                    }
                                    showAppSnack(context, result.message, error: !result.ok);
                                  },
                            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1C8F7A), foregroundColor: Colors.white, disabledBackgroundColor: const Color(0xFFB7C7C0), minimumSize: const Size(0, 34), padding: const EdgeInsets.symmetric(horizontal: 14)),
                            child: Text(inAction ? 'x1 yolda' : 'Yola Çık', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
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

/// Haritanın solunda, kenara yakın ama yapışık olmayan gidilebilecek yerler
/// menüsü: mağaza, iş yeri, Sahibinden konumları ve yakın POI'ler.
class _MapPlacesMenu extends StatelessWidget {
  const _MapPlacesMenu({required this.places, required this.onSelected});

  final List<_MapPlace> places;
  final ValueChanged<_MapPlace> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('map_places_menu'),
      width: 156,
      height: 232,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 14, offset: Offset(0, 6))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 8, 7),
            decoration: const BoxDecoration(color: Color(0xFFF1F7F5)),
            child: const Row(
              children: [
                Icon(Icons.format_list_bulleted_rounded, size: 15, color: Color(0xFF1C8F7A)),
                SizedBox(width: 5),
                Expanded(
                  child: Text(
                    'Gidilecek Yerler',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: Color(0xFF1F2A21)),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: EdgeInsets.zero,
              itemCount: places.length,
              separatorBuilder: (_, _) => const Divider(height: 1, indent: 34, color: Color(0xFFE6EDEA)),
              itemBuilder: (context, index) {
                final place = places[index];
                return InkWell(
                  key: Key('map_place_${place.id}'),
                  onTap: () => onSelected(place),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    child: Row(
                      children: [
                        Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(color: place.color.withValues(alpha: 0.14), shape: BoxShape.circle),
                          child: Icon(place.icon, size: 13, color: place.color),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                place.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF1F2A21)),
                              ),
                              Text(
                                place.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: Color(0xFF6E7B6E)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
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
          Text('Kadıköy · İstanbul', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF1F2A21))),
        ],
      ),
    );
  }
}

class _MapControlButton extends StatelessWidget {
  const _MapControlButton({super.key, required this.icon, required this.tooltip, required this.onTap, this.active = false});

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active ? const Color(0xFF1C8F7A) : Colors.white,
        shape: const CircleBorder(),
        elevation: 2,
        shadowColor: const Color(0x44000000),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: 38, height: 38, child: Icon(icon, size: 19, color: active ? Colors.white : const Color(0xFF1F2A21))),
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
          const SizedBox(width: 8),
          Flexible(
            flex: 2,
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF1F2A21)),
            ),
          ),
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
    required this.matrixOf,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final _MapGeometry geometry;
  final Matrix4 Function() matrixOf;

  @override
  void paint(Canvas canvas, Size size) {
    final matrix = matrixOf();
    final scale = matrix.getMaxScaleOnAxis();
    final inverse = Matrix4.copy(matrix)..invert();
    final c0 = MatrixUtils.transformPoint(inverse, Offset.zero);
    final c1 = MatrixUtils.transformPoint(inverse, Offset(size.width, 0));
    final c2 = MatrixUtils.transformPoint(inverse, Offset(size.width, size.height));
    final c3 = MatrixUtils.transformPoint(inverse, Offset(0, size.height));
    final minX = math.min(math.min(c0.dx, c1.dx), math.min(c2.dx, c3.dx));
    final maxX = math.max(math.max(c0.dx, c1.dx), math.max(c2.dx, c3.dx));
    final minY = math.min(math.min(c0.dy, c1.dy), math.min(c2.dy, c3.dy));
    final maxY = math.max(math.max(c0.dy, c1.dy), math.max(c2.dy, c3.dy));
    final visible = Rect.fromLTRB(minX, minY, maxX, maxY);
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
  bool shouldRepaint(covariant _MapPainter old) => old.geometry != geometry || old.matrixOf != matrixOf;
}

/// Haritanın üzerine, yakınlaştırmadan bağımsız sabit ekran boyutunda çizilen
/// katman: seçili nokta, kendi dükkânın, oyuncu ve rota. Haritada sürekli
/// nokta gösterilmez; nokta yalnızca dokunularak seçilen yer için belirir.
class _MapOverlayPainter extends CustomPainter {
  _MapOverlayPainter({
    required this.projection,
    required this.matrix,
    required this.selected,
    required this.selectedOsm,
    required this.selectedPoi,
    required this.routeTarget,
    required this.route,
    required this.storeLat,
    required this.storeLon,
    required this.playerLat,
    required this.playerLon,
    required this.ownedIds,
    required this.geometry,
    required this.buildings,
    required this.maxScale,
  });

  final _MapProjection projection;
  final Matrix4 matrix;
  final BuildingDef? selected;
  final _MapBuilding? selectedOsm;
  final _MapPoi? selectedPoi;
  final _PlaceTarget? routeTarget;
  final RoutePath? route;
  final double storeLat;
  final double storeLon;
  final double playerLat;
  final double playerLon;
  final Set<String> ownedIds;
  final _MapGeometry geometry;
  final List<_MapBuilding> buildings;
  final double maxScale;

  Offset _screen(double lon, double lat) => MatrixUtils.transformPoint(matrix, projection.project(lon, lat));

  /// En yüksek yakınlaştırmada görünür binalara tür ikonu çizer.
  void _drawBuildingIcons(Canvas canvas, Size size) {
    final scale = matrix.getMaxScaleOnAxis();
    if (scale < maxScale * 0.97) return;
    final inverse = Matrix4.copy(matrix)..invert();
    final corners = [
      MatrixUtils.transformPoint(inverse, Offset.zero),
      MatrixUtils.transformPoint(inverse, Offset(size.width, 0)),
      MatrixUtils.transformPoint(inverse, Offset(size.width, size.height)),
      MatrixUtils.transformPoint(inverse, Offset(0, size.height)),
    ];
    var minX = double.infinity, minY = double.infinity;
    var maxX = -double.infinity, maxY = -double.infinity;
    for (final c in corners) {
      if (c.dx < minX) minX = c.dx;
      if (c.dx > maxX) maxX = c.dx;
      if (c.dy < minY) minY = c.dy;
      if (c.dy > maxY) maxY = c.dy;
    }
    final indices = geometry.visibleBuildingIndices(Rect.fromLTRB(minX, minY, maxX, maxY));
    for (final i in indices) {
      if (i < 0 || i >= buildings.length) continue;
      final scene = Offset(geometry.bldCentroidXY[i * 2], geometry.bldCentroidXY[i * 2 + 1]);
      final pos = MatrixUtils.transformPoint(matrix, scene);
      if (pos.dx < -12 || pos.dx > size.width + 12 || pos.dy < -12 || pos.dy > size.height + 12) continue;
      final b = buildings[i];
      final color = _osmBuildingColor(b.kind);
      canvas.drawCircle(pos, 9.5, Paint()..color = Colors.white.withValues(alpha: 0.95));
      canvas.drawCircle(
        pos,
        9.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = color,
      );
      final icon = _osmBuildingIcon(b.kind);
      final tp = TextPainter(
        text: TextSpan(
          text: String.fromCharCode(icon.codePoint),
          style: TextStyle(fontFamily: icon.fontFamily, package: icon.fontPackage, fontSize: 11, height: 1.0, color: color),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, pos - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final white = Paint()..color = Colors.white;
    final playerPos = _screen(playerLon, playerLat);

    _drawBuildingIcons(canvas, size);

    // Rota: yalnızca oyuncunun bulunduğu andan hedefe kalan yol çizilir;
    // böylece hareket sırasında geçilen kısım arkada karışmaz.
    final target = routeTarget;
    if (target != null) {
      final targetPos = _screen(target.lon, target.lat);
      final roadRoute = route;
      if (roadRoute != null && roadRoute.points.isNotEmpty) {
        final pts = <Offset>[
          for (final pt in roadRoute.points) _screen(pt.lon, pt.lat),
          targetPos,
        ];
        var bestD2 = double.infinity;
        var bestPoint = pts.first;
        var bestSeg = 0;
        for (var i = 0; i + 1 < pts.length; i++) {
          final a = pts[i];
          final b = pts[i + 1];
          final abx = b.dx - a.dx;
          final aby = b.dy - a.dy;
          final len2 = abx * abx + aby * aby;
          final t = len2 <= 0 ? 0.0 : (((playerPos.dx - a.dx) * abx + (playerPos.dy - a.dy) * aby) / len2).clamp(0.0, 1.0);
          final qx = a.dx + abx * t;
          final qy = a.dy + aby * t;
          final dx = qx - playerPos.dx;
          final dy = qy - playerPos.dy;
          final d2 = dx * dx + dy * dy;
          if (d2 < bestD2) {
            bestD2 = d2;
            bestPoint = Offset(qx, qy);
            bestSeg = i;
          }
        }
        final path = Path()
          ..moveTo(playerPos.dx, playerPos.dy)
          ..lineTo(bestPoint.dx, bestPoint.dy);
        for (var i = bestSeg + 1; i < pts.length; i++) {
          path.lineTo(pts[i].dx, pts[i].dy);
        }
        _drawRoutePath(canvas, path);
      } else {
        final path = Path()
          ..moveTo(playerPos.dx, playerPos.dy)
          ..lineTo(targetPos.dx, targetPos.dy);
        _drawRoutePath(canvas, path);
      }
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

    // Seçilen OSM binası tek nokta olarak işaretlenir.
    final osm = selectedOsm;
    if (osm != null) {
      final o = _screen(osm.lon, osm.lat);
      final color = _osmBuildingColor(osm.kind);
      final isOwned = ownedIds.contains(osm.id);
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

  void _drawRoutePath(Canvas canvas, Path path) {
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
      old.selectedOsm != selectedOsm ||
      old.selectedPoi != selectedPoi ||
      old.routeTarget != routeTarget ||
      old.route != route ||
      old.playerLat != playerLat ||
      old.playerLon != playerLon ||
      old.ownedIds.length != ownedIds.length ||
      old.geometry != geometry ||
      old.buildings != buildings ||
      old.maxScale != maxScale;
}
