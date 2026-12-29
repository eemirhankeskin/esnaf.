import 'package:intl/intl.dart';

final NumberFormat _decimal = NumberFormat.decimalPattern('tr_TR');

/// Tüm parasal değerler kuruş cinsinden tam sayıdır.
String formatMoney(int kurus, {bool whole = false}) {
  final negative = kurus < 0;
  final abs = kurus.abs();
  final sign = negative ? '-' : '';
  if (whole) {
    final lira = (abs + 50) ~/ 100;
    return '$sign₺${_decimal.format(lira)}';
  }
  final lira = abs ~/ 100;
  final rem = abs % 100;
  if (rem == 0) return '$sign₺${_decimal.format(lira)}';
  return '$sign₺${_decimal.format(lira)},${rem.toString().padLeft(2, '0')}';
}

String formatSignedMoney(int kurus, {bool whole = true}) {
  if (kurus > 0) return '+${formatMoney(kurus, whole: whole)}';
  return formatMoney(kurus, whole: whole);
}

String formatCompactMoney(int kurus) {
  final lira = kurus / 100;
  final abs = lira.abs();
  final sign = lira < 0 ? '-' : '';
  if (abs >= 1000000) return '$sign₺${(abs / 1000000).toStringAsFixed(1)} Mn';
  if (abs >= 1000) return '$sign₺${(abs / 1000).toStringAsFixed(0)} B';
  return '$sign₺${abs.toStringAsFixed(0)}';
}

String formatPercent(num value, {int digits = 0}) {
  return '%${value.toStringAsFixed(digits).replaceAll('.', ',')}';
}

String formatRateBps(int bps) {
  final value = bps / 100;
  return '%${value.toStringAsFixed(value == value.roundToDouble() ? 0 : 1).replaceAll('.', ',')}';
}

/// 1 = %100 olacak şekilde 0..1 arası oranı yüzde metnine çevirir.
String formatRatio(double ratio, {int digits = 0}) => formatPercent(ratio * 100, digits: digits);

/// Metin alanında düzenlenebilir TL değeri: 1250 kuruş -> "12,50".
String editableTl(int kurus) => (kurus / 100).toStringAsFixed(2).replaceAll('.', ',');

/// "12,50", "12.50" veya "1.250,00" gibi girdileri kuruşa çevirir.
int? parseTlToKurus(String raw) {
  var normalized = raw.replaceAll('₺', '').replaceAll(' ', '').trim();
  if (normalized.isEmpty) return null;
  if (normalized.contains(',')) {
    normalized = normalized.replaceAll('.', '').replaceAll(',', '.');
  }
  final value = double.tryParse(normalized);
  if (value == null || value <= 0) return null;
  return (value * 100).round();
}

int clampInt(int value, int min, int max) => value < min ? min : (value > max ? max : value);

double clampDouble(double value, double min, double max) => value < min ? min : (value > max ? max : value);

/// Pozitif veya negatif sayıyı en yakın tam sayıya yuvarlar (yarım yukarı).
int roundHalfUp(double value) {
  if (value >= 0) return (value + 0.5).floor();
  return -((-value + 0.5).floor());
}
