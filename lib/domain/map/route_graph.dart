import 'dart:math' as math;

/// Harita üzerindeki rota noktası (boylam, enlem).
class RoutePoint {
  const RoutePoint(this.lon, this.lat);

  final double lon;
  final double lat;
}

/// Gerçek yol ağı üzerinden bulunan rota.
class RoutePath {
  const RoutePath({required this.points, required this.distanceMeters});

  final List<RoutePoint> points;
  final double distanceMeters;

  double get distanceKm => distanceMeters / 1000;
}

/// OpenStreetMap yollarından üretilmiş çevrimdışı rota grafiği.
/// A* algoritmasıyla en kısa yolu bulur; duvar saati/rastgelelik kullanmaz.
class RouteGraph {
  RouteGraph._(this._lons, this._lats, this._adj);

  final List<double> _lons;
  final List<double> _lats;
  final List<List<int>> _adj;

  int get nodeCount => _lons.length;

  factory RouteGraph.fromJson(Map<String, dynamic> json) {
    final rawNodes = (json['nodes'] as List).cast<List>();
    final count = rawNodes.length;
    final lons = List<double>.filled(count, 0);
    final lats = List<double>.filled(count, 0);
    for (var i = 0; i < count; i++) {
      final p = rawNodes[i];
      lons[i] = (p[0] as num).toDouble() / 100000.0;
      lats[i] = (p[1] as num).toDouble() / 100000.0;
    }
    final adj = List.generate(count, (_) => <int>[], growable: false);
    for (final raw in (json['edges'] as List).cast<List>()) {
      final a = (raw[0] as num).round();
      final b = (raw[1] as num).round();
      if (a < 0 || b < 0 || a >= count || b >= count || a == b) continue;
      adj[a].add(b);
      adj[b].add(a);
    }
    return RouteGraph._(lons, lats, adj);
  }

  double _dist(int a, int b) {
    final lat = (_lats[a] + _lats[b]) * 0.5 * math.pi / 180;
    final dy = (_lats[b] - _lats[a]) * 111000.0;
    final dx = (_lons[b] - _lons[a]) * 111000.0 * math.cos(lat);
    return math.sqrt(dx * dx + dy * dy);
  }

  int _nearest(double lon, double lat) {
    final cosLat = math.cos(lat * math.pi / 180);
    var best = 0;
    var bestD = double.infinity;
    for (var i = 0; i < _lons.length; i++) {
      final dx = (_lons[i] - lon) * cosLat;
      final dy = _lats[i] - lat;
      final d = dx * dx + dy * dy;
      if (d < bestD) {
        bestD = d;
        best = i;
      }
    }
    return best;
  }

  /// [fromLon]/[fromLat] noktasından [toLon]/[toLat] noktasına en kısa
  /// yol ağı rotasını döndürür. Yol bulunamazsa null.
  RoutePath? findRoute({
    required double fromLon,
    required double fromLat,
    required double toLon,
    required double toLat,
  }) {
    if (_lons.isEmpty) return null;
    final start = _nearest(fromLon, fromLat);
    final goal = _nearest(toLon, toLat);
    if (start == goal) {
      return RoutePath(
        points: [RoutePoint(_lons[start], _lats[start])],
        distanceMeters: 0,
      );
    }
    final count = _lons.length;
    final gScore = List<double>.filled(count, double.infinity);
    final prev = List<int>.filled(count, -1);
    final closed = List<bool>.filled(count, false);
    final heap = _MinHeap();
    gScore[start] = 0;
    heap.push(_dist(start, goal), start);
    while (heap.isNotEmpty) {
      final entry = heap.pop();
      final current = entry.node;
      if (closed[current]) continue;
      if (current == goal) break;
      closed[current] = true;
      for (final next in _adj[current]) {
        if (closed[next]) continue;
        final candidate = gScore[current] + _dist(current, next);
        if (candidate < gScore[next]) {
          gScore[next] = candidate;
          prev[next] = current;
          heap.push(candidate + _dist(next, goal), next);
        }
      }
    }
    if (prev[goal] == -1) return null;
    final ids = <int>[];
    for (var cur = goal; cur != -1; cur = prev[cur]) {
      ids.add(cur);
      if (cur == start) break;
    }
    if (ids.last != start) return null;
    final points = [
      for (final id in ids.reversed) RoutePoint(_lons[id], _lats[id]),
    ];
    return RoutePath(points: List.unmodifiable(points), distanceMeters: gScore[goal]);
  }
}

class _HeapEntry {
  const _HeapEntry(this.f, this.node);
  final double f;
  final int node;
}

class _MinHeap {
  final List<_HeapEntry> _items = [];

  bool get isNotEmpty => _items.isNotEmpty;

  void push(double f, int node) {
    _items.add(_HeapEntry(f, node));
    var i = _items.length - 1;
    while (i > 0) {
      final parent = (i - 1) >> 1;
      if (_items[parent].f <= _items[i].f) break;
      final tmp = _items[parent];
      _items[parent] = _items[i];
      _items[i] = tmp;
      i = parent;
    }
  }

  _HeapEntry pop() {
    final top = _items.first;
    final last = _items.removeLast();
    if (_items.isNotEmpty) {
      _items[0] = last;
      var i = 0;
      final n = _items.length;
      while (true) {
        final left = i * 2 + 1;
        final right = left + 1;
        var smallest = i;
        if (left < n && _items[left].f < _items[smallest].f) smallest = left;
        if (right < n && _items[right].f < _items[smallest].f) smallest = right;
        if (smallest == i) break;
        final tmp = _items[smallest];
        _items[smallest] = _items[i];
        _items[i] = tmp;
        i = smallest;
      }
    }
    return top;
  }
}
