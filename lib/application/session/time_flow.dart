/// Zaman widget'ındaki hız seçenekleri: 1×, 60× ve 600×.
/// Ekranda sırasıyla x1, x2 ve x3 olarak etiketlenir.
const List<int> timeSpeedOptions = [1, 60, 600];

int nextTimeSpeed(int current) {
  final index = timeSpeedOptions.indexOf(current);
  if (index < 0) return timeSpeedOptions.first;
  return timeSpeedOptions[(index + 1) % timeSpeedOptions.length];
}

String timeSpeedLabel(int speed) => switch (speed) {
      60 => 'x2',
      600 => 'x3',
      _ => 'x1',
    };
