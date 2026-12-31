import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/domain/map/poi_hours.dart';

void main() {
  test('banka hafta içi 09-17, cumartesi 09-13, pazar kapalı', () {
    expect(PoiHours.isOpen(category: 'bank', weekDay: 0, minuteOfDay: 10 * 60), isTrue);
    expect(PoiHours.isOpen(category: 'bank', weekDay: 0, minuteOfDay: 17 * 60), isFalse);
    expect(PoiHours.isOpen(category: 'bank', weekDay: 5, minuteOfDay: 12 * 60), isTrue);
    expect(PoiHours.isOpen(category: 'bank', weekDay: 5, minuteOfDay: 14 * 60), isFalse);
    expect(PoiHours.isOpen(category: 'bank', weekDay: 6, minuteOfDay: 10 * 60), isFalse);
  });

  test('market, restoran, eczane ve sanayi saatleri', () {
    expect(PoiHours.isOpen(category: 'market', weekDay: 6, minuteOfDay: 21 * 60), isTrue);
    expect(PoiHours.isOpen(category: 'market', weekDay: 6, minuteOfDay: 22 * 60), isFalse);
    expect(PoiHours.isOpen(category: 'food', weekDay: 2, minuteOfDay: 22 * 60), isTrue);
    expect(PoiHours.isOpen(category: 'food', weekDay: 2, minuteOfDay: 23 * 60), isFalse);
    expect(PoiHours.isOpen(category: 'pharmacy', weekDay: 3, minuteOfDay: 19 * 60), isTrue);
    expect(PoiHours.isOpen(category: 'industry', weekDay: 6, minuteOfDay: 10 * 60), isFalse);
    expect(PoiHours.isOpen(category: 'industry', weekDay: 5, minuteOfDay: 10 * 60), isTrue);
  });

  test('taksi, akaryakıt ve park her zaman; toplu taşıma 06-24 açık', () {
    expect(PoiHours.isOpen(category: 'taxi', weekDay: 6, minuteOfDay: 3 * 60), isTrue);
    expect(PoiHours.isOpen(category: 'fuel', weekDay: 6, minuteOfDay: 3 * 60), isTrue);
    expect(PoiHours.isOpen(category: 'park', weekDay: 6, minuteOfDay: 3 * 60), isTrue);
    expect(PoiHours.isOpen(category: 'metro', weekDay: 1, minuteOfDay: 5 * 60), isFalse);
    expect(PoiHours.isOpen(category: 'metro', weekDay: 1, minuteOfDay: 6 * 60), isTrue);
    expect(PoiHours.hoursLabel('taxi'), '24 saat açık');
  });
}
