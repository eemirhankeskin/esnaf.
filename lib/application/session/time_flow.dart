/// Zaman hızlandırma seçenekleri (normal akış 1×; test/denge için üst hızlar).
const List<int> timeSpeedOptions = [1, 60, 600, 3600];

int nextTimeSpeed(int current) {
  final index = timeSpeedOptions.indexOf(current);
  if (index < 0) return timeSpeedOptions.first;
  return timeSpeedOptions[(index + 1) % timeSpeedOptions.length];
}

String timeSpeedLabel(int speed) => '$speed×';
