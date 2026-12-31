/// Oyunun iki zaman hızı vardır: x1 (60×) ve x2 (600×).
/// Varsayılan hız x1'dir; en yüksek hız x2'dir.
const int defaultTimeSpeed = 60;
const List<int> timeSpeedOptions = [60, 600];

int nextTimeSpeed(int current) {
  final index = timeSpeedOptions.indexOf(current);
  if (index < 0) return timeSpeedOptions.first;
  return timeSpeedOptions[(index + 1) % timeSpeedOptions.length];
}

String timeSpeedLabel(int speed) => speed >= 600 ? 'x2' : 'x1';
