/// Deterministik, platformdan bağımsız xorshift32 üreteci.
/// Motorlarda asla `Random()` veya `DateTime.now()` kullanılmaz.
class GameRandom {
  GameRandom(int seed) : _state = (seed & 0xFFFFFFFF) == 0 ? 0x9E3779B9 : (seed & 0xFFFFFFFF);

  int _state;

  int nextUint32() {
    var x = _state;
    x ^= (x << 13) & 0xFFFFFFFF;
    x ^= x >> 17;
    x ^= (x << 5) & 0xFFFFFFFF;
    _state = x & 0xFFFFFFFF;
    return _state;
  }

  double nextDouble() => nextUint32() / 4294967296.0;

  int range(int minInclusive, int maxExclusive) {
    if (maxExclusive <= minInclusive) return minInclusive;
    return minInclusive + (nextUint32() % (maxExclusive - minInclusive));
  }

  bool chanceBps(int bps) {
    if (bps <= 0) return false;
    if (bps >= 10000) return true;
    return nextUint32() % 10000 < bps;
  }

  /// [min, max] aralığında düzgün dağılımlı sapma.
  double noise(double amplitude) => (nextDouble() * 2 - 1) * amplitude;

  double factor(double amplitude) => 1 + noise(amplitude);

  /// Beklenen değeri tohumlanmış olasılıkla tam sayıya çevirir.
  int stochasticRound(double value) {
    if (value <= 0) return 0;
    final base = value.floor();
    final frac = value - base;
    return nextDouble() < frac ? base + 1 : base;
  }
}

/// Ana tohum, gün ve amaç akışından bağımsız alt tohum üretir.
int deriveSeed(int seed, int dayNumber, int stream) {
  var h = 0x811C9DC5;
  void mix(int v) {
    h ^= v & 0xFFFFFFFF;
    h = (h * 0x01000193) & 0xFFFFFFFF;
  }

  mix(seed);
  mix(dayNumber);
  mix(stream);
  mix(0x9E3779B9);
  return h == 0 ? 0x1234567 : h;
}

class RngStreams {
  static const economy = 1;
  static const market = 2;
  static const customers = 3;
  static const staff = 4;
  static const events = 5;
  static const hiring = 6;
  static const demandNoise = 7;
  static const listingMarket = 8;
  static const vehicles = 9;
  static const cards = 10;
  static const sleep = 11;
}
