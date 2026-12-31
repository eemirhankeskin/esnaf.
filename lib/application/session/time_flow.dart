/// Zaman widget'ındaki hız seçenekleri: yalnızca 1× ve 60×.
const List<int> timeSpeedOptions = [1, 60];

int nextTimeSpeed(int current) {
  final index = timeSpeedOptions.indexOf(current);
  if (index < 0) return timeSpeedOptions.first;
  return timeSpeedOptions[(index + 1) % timeSpeedOptions.length];
}

String timeSpeedLabel(int speed) => '$speed×';
