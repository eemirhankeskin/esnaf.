/// Oyun takvimine göre deterministik hava durumu.
/// Hava, müşteri trafiğini ve mevsimsel ürün talebini etkiler.
enum WeatherKind { rainy, cloudy, sunny, windy }

class WeatherInfo {
  const WeatherInfo({
    required this.kind,
    required this.description,
    required this.lowC,
    required this.highC,
  });

  final WeatherKind kind;
  final String description;
  final int lowC;
  final int highC;

  String get temperatureLabel => '$lowC° / $highC°';
}

/// Verilen tarih için mevsimsel hava durumu (ay bazlı, deterministik).
WeatherInfo weatherFor(DateTime date) {
  if (date.month == 12 || date.month <= 2) {
    return const WeatherInfo(kind: WeatherKind.rainy, description: 'Soğuk ve yağışlı', lowC: 4, highC: 9);
  }
  if (date.month <= 5) {
    return const WeatherInfo(kind: WeatherKind.cloudy, description: 'Ilık ve parçalı bulutlu', lowC: 11, highC: 19);
  }
  if (date.month <= 8) {
    return const WeatherInfo(kind: WeatherKind.sunny, description: 'Sıcak ve güneşli', lowC: 22, highC: 31);
  }
  return const WeatherInfo(kind: WeatherKind.windy, description: 'Serin ve rüzgârlı', lowC: 12, highC: 20);
}
