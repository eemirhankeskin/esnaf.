/// Zaman widget'ındaki hız seçenekleri: 1× ve 60× (eylem hızı).
/// Ekranda sırasıyla x1 ve x2 olarak etiketlenir; en yüksek hız x2'dir.
const List<int> timeSpeedOptions = [1, 60];

int nextTimeSpeed(int current) {
  final index = timeSpeedOptions.indexOf(current);
  if (index < 0) return timeSpeedOptions.first;
  return timeSpeedOptions[(index + 1) % timeSpeedOptions.length];
}

String timeSpeedLabel(int speed) => speed > 1 ? 'x2' : 'x1';
