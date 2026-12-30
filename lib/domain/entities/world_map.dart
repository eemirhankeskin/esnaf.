double _wd(Map<String, dynamic> j, String k, double fallback) => (j[k] as num?)?.toDouble() ?? fallback;

/// Oyuncunun haritadaki konumu ve sahip olduğu binalar.
class WorldMapState {
  WorldMapState({
    this.lat = 40.9900,
    this.lon = 29.0300,
    this.currentBuildingId = 'store',
    List<String>? ownedBuildingIds,
  }) : ownedBuildingIds = ownedBuildingIds ?? [];

  factory WorldMapState.initial() => WorldMapState();

  double lat;
  double lon;
  String? currentBuildingId;
  List<String> ownedBuildingIds;

  bool owns(String buildingId) => ownedBuildingIds.contains(buildingId);

  Map<String, dynamic> toJson() => {
        'lat': lat,
        'lon': lon,
        'currentBuildingId': currentBuildingId,
        'ownedBuildingIds': ownedBuildingIds,
      };

  factory WorldMapState.fromJson(Map<String, dynamic>? j) {
    if (j == null) return WorldMapState.initial();
    return WorldMapState(
      lat: _wd(j, 'lat', 40.9900),
      lon: _wd(j, 'lon', 29.0300),
      currentBuildingId: j['currentBuildingId'] as String?,
      ownedBuildingIds: ((j['ownedBuildingIds'] as List?) ?? const []).cast<String>().toList(),
    );
  }
}
