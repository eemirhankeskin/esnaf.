double _wd(Map<String, dynamic> j, String k, double fallback) => (j[k] as num?)?.toDouble() ?? fallback;
int _wi(Map<String, dynamic> j, String k, [int fallback = 0]) => (j[k] as num?)?.round() ?? fallback;

/// Haritada aktif yolculuğun özeti (hedef, mod, varış zamanı, mesafe).
class MapRouteState {
  MapRouteState({
    required this.targetId,
    required this.targetName,
    required this.mode,
    required this.arrivalGameMinutes,
    required this.distanceMeters,
    this.startGameMinutes = 0,
    this.fromLat = 0,
    this.fromLon = 0,
    this.targetLat = 0,
    this.targetLon = 0,
    this.isPoi = false,
  });

  final String targetId;
  final String targetName;
  final String mode;
  final int arrivalGameMinutes;
  final int distanceMeters;
  final int startGameMinutes;
  final double fromLat;
  final double fromLon;
  final double targetLat;
  final double targetLon;
  final bool isPoi;

  int get durationMinutes => arrivalGameMinutes - startGameMinutes;

  Map<String, dynamic> toJson() => {
        'targetId': targetId,
        'targetName': targetName,
        'mode': mode,
        'arrivalGameMinutes': arrivalGameMinutes,
        'distanceMeters': distanceMeters,
        'startGameMinutes': startGameMinutes,
        'fromLat': fromLat,
        'fromLon': fromLon,
        'targetLat': targetLat,
        'targetLon': targetLon,
        'isPoi': isPoi,
      };

  factory MapRouteState.fromJson(Map<String, dynamic> j) => MapRouteState(
        targetId: j['targetId'] as String? ?? '',
        targetName: j['targetName'] as String? ?? '',
        mode: j['mode'] as String? ?? 'walk',
        arrivalGameMinutes: _wi(j, 'arrivalGameMinutes'),
        distanceMeters: _wi(j, 'distanceMeters'),
        startGameMinutes: _wi(j, 'startGameMinutes'),
        fromLat: _wd(j, 'fromLat', 0),
        fromLon: _wd(j, 'fromLon', 0),
        targetLat: _wd(j, 'targetLat', 0),
        targetLon: _wd(j, 'targetLon', 0),
        isPoi: j['isPoi'] as bool? ?? false,
      );
}

/// Oyuncunun haritadaki konumu, sahip olduğu binalar, keşfettiği yerler ve
/// aktif rota bilgisi.
class WorldMapState {
  WorldMapState({
    this.lat = 40.9900,
    this.lon = 29.0300,
    this.currentBuildingId = 'store',
    this.currentPoiId,
    List<String>? ownedBuildingIds,
    List<String>? discoveredPlaceIds,
    this.activeRoute,
    this.istanbulKartKurus = 0,
    this.abonmanUntilDay = 0,
    this.homeBuildingId,
  })  : ownedBuildingIds = ownedBuildingIds ?? [],
        discoveredPlaceIds = discoveredPlaceIds ?? [];

  factory WorldMapState.initial() => WorldMapState();

  double lat;
  double lon;
  String? currentBuildingId;
  String? currentPoiId;
  List<String> ownedBuildingIds;
  List<String> discoveredPlaceIds;
  MapRouteState? activeRoute;

  /// İstanbulkart bakiye (kuruş).
  int istanbulKartKurus;

  /// İstanbulkart abonmanının geçerli olduğu son oyun günü (dahil); 0 = yok.
  int abonmanUntilDay;

  /// Oyuncunun kiraladığı veya satın aldığı evin bina kimliği; yoksa null.
  String? homeBuildingId;

  bool hasAbonmanOn(int dayNumber) => dayNumber > 0 && abonmanUntilDay >= dayNumber;

  int abonmanRemainingDays(int dayNumber) => hasAbonmanOn(dayNumber) ? abonmanUntilDay - dayNumber + 1 : 0;

  bool owns(String buildingId) => ownedBuildingIds.contains(buildingId);

  /// Bir yeri (bina veya POI) keşfedilenlere ekler; yeni eklendiyse true.
  bool discover(String placeId) {
    if (discoveredPlaceIds.contains(placeId)) return false;
    discoveredPlaceIds.add(placeId);
    return true;
  }

  Map<String, dynamic> toJson() => {
        'lat': lat,
        'lon': lon,
        'currentBuildingId': currentBuildingId,
        'currentPoiId': currentPoiId,
        'ownedBuildingIds': ownedBuildingIds,
        'discoveredPlaceIds': discoveredPlaceIds,
        'activeRoute': activeRoute?.toJson(),
        'istanbulKartKurus': istanbulKartKurus,
        'abonmanUntilDay': abonmanUntilDay,
        'homeBuildingId': homeBuildingId,
      };

  factory WorldMapState.fromJson(Map<String, dynamic>? j) {
    if (j == null) return WorldMapState.initial();
    final route = j['activeRoute'];
    return WorldMapState(
      lat: _wd(j, 'lat', 40.9900),
      lon: _wd(j, 'lon', 29.0300),
      currentBuildingId: j['currentBuildingId'] as String?,
      currentPoiId: j['currentPoiId'] as String?,
      ownedBuildingIds: ((j['ownedBuildingIds'] as List?) ?? const []).cast<String>().toList(),
      discoveredPlaceIds: ((j['discoveredPlaceIds'] as List?) ?? const []).cast<String>().toList(),
      activeRoute: route is Map ? MapRouteState.fromJson(Map<String, dynamic>.from(route)) : null,
      istanbulKartKurus: _wi(j, 'istanbulKartKurus'),
      abonmanUntilDay: _wi(j, 'abonmanUntilDay'),
      homeBuildingId: j['homeBuildingId'] as String?,
    );
  }
}
