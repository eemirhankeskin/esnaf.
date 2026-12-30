int _t(Map<String, dynamic> j, String k) => (j[k] as num?)?.round() ?? 0;

/// Tube uygulamasındaki reklam izleme durumu. Her gün en fazla
/// [maxDailyAds] reklam izlenebilir; her reklam [adRewardKurus] gelir getirir.
class TubeState {
  TubeState({
    this.lastAdDay = 0,
    this.adsWatchedToday = 0,
    this.totalAdsWatched = 0,
    this.totalRewardKurus = 0,
  });

  factory TubeState.initial() => TubeState();

  static const int maxDailyAds = 3;
  static const int adRewardKurus = 2500;

  int lastAdDay;
  int adsWatchedToday;
  int totalAdsWatched;
  int totalRewardKurus;

  int adsRemainingOn(int dayNumber) {
    if (lastAdDay != dayNumber) return maxDailyAds;
    final remaining = maxDailyAds - adsWatchedToday;
    return remaining < 0 ? 0 : remaining;
  }

  Map<String, dynamic> toJson() => {
        'lastAdDay': lastAdDay,
        'adsWatchedToday': adsWatchedToday,
        'totalAdsWatched': totalAdsWatched,
        'totalRewardKurus': totalRewardKurus,
      };

  factory TubeState.fromJson(Map<String, dynamic>? j) {
    if (j == null) return TubeState.initial();
    return TubeState(
      lastAdDay: _t(j, 'lastAdDay'),
      adsWatchedToday: _t(j, 'adsWatchedToday'),
      totalAdsWatched: _t(j, 'totalAdsWatched'),
      totalRewardKurus: _t(j, 'totalRewardKurus'),
    );
  }
}
