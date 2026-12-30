import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/domain/map/route_graph.dart';

void main() {
  late RouteGraph graph;
  late List<Map<String, dynamic>> buildings;

  setUpAll(() {
    final rawGraph = File('assets/map/route_graph.json').readAsStringSync();
    graph = RouteGraph.fromJson(Map<String, dynamic>.from(jsonDecode(rawGraph) as Map));
    final rawBuildings = File('assets/data/buildings.json').readAsStringSync();
    buildings = ((jsonDecode(rawBuildings) as Map)['buildings'] as List).cast<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  });

  test('rota grafiği yüklenir ve gerçek yol ağı üzerinden rota bulur', () {
    expect(graph.nodeCount, greaterThan(40000));
    final route = graph.findRoute(fromLon: 29.0300, fromLat: 40.9900, toLon: 29.0715, toLat: 40.98401);
    expect(route, isNotNull);
    expect(route!.points.length, greaterThan(5));
    expect(route.distanceMeters, greaterThan(1500));
    expect(route.distanceKm, lessThan(15));
    // İlk ve son nokta başlangıç/hedefe makul yakınlıkta (yola bağlanma).
    final first = route.points.first;
    final last = route.points.last;
    expect((first.lon - 29.0300).abs(), lessThan(0.01));
    expect((first.lat - 40.9900).abs(), lessThan(0.01));
    expect((last.lon - 29.0715).abs(), lessThan(0.01));
    expect((last.lat - 40.98401).abs(), lessThan(0.01));
  });

  test('rota deterministiktir; ikinci çağrı aynı sonucu verir', () {
    final a = graph.findRoute(fromLon: 29.0300, fromLat: 40.9900, toLon: 29.0715, toLat: 40.98401)!;
    final b = graph.findRoute(fromLon: 29.0300, fromLat: 40.9900, toLon: 29.0715, toLat: 40.98401)!;
    expect(b.points.length, a.points.length);
    expect(b.distanceMeters, a.distanceMeters);
    for (var i = 0; i < a.points.length; i++) {
      expect(b.points[i].lon, a.points[i].lon);
      expect(b.points[i].lat, a.points[i].lat);
    }
  });

  test('boğazın iki yakası arasında da rota bulunur (Beşiktaş)', () {
    final route = graph.findRoute(fromLon: 29.0300, fromLat: 40.9900, toLon: 29.0, toLat: 41.04);
    expect(route, isNotNull);
    expect(route!.distanceMeters, greaterThan(5000));
  });

  test('aynı noktaya rota tek noktadan oluşur', () {
    final route = graph.findRoute(fromLon: 29.0300, fromLat: 40.9900, toLon: 29.0300, toLat: 40.9900);
    expect(route, isNotNull);
    expect(route!.points, isNotEmpty);
    expect(route.distanceMeters, 0);
  });

  test('satılık 72 binanın tamamına marketten rota bulunabilir', () {
    expect(buildings.length, 72);
    for (final b in buildings) {
      final route = graph.findRoute(
        fromLon: 29.0300,
        fromLat: 40.9900,
        toLon: (b['lon'] as num).toDouble(),
        toLat: (b['lat'] as num).toDouble(),
      );
      expect(route, isNotNull, reason: '${b['id']} için rota bulunamadı');
      expect(route!.points, isNotEmpty);
    }
  });
}
