/// Deterministik IBAN üretimi ve doğrulaması (oyun içi banka hesapları).
/// Türkiye IBAN'ı 26 karakterdir: TR + 2 kontrol + 22 karakter BBAN.
abstract final class IbanMath {
  static const bankCodes = <String, String>{
    'bank_tarim': '00061',
    'bank_netpara': '00134',
    'bank_emek': '00207',
  };

  static const bankNames = <String, String>{
    'bank_tarim': 'Tarım Bankası',
    'bank_netpara': 'NetPara',
    'bank_emek': 'Emek Bankası',
  };

  /// Boşlukları temizler ve büyük harfe çevirir.
  static String normalize(String raw) => raw.replaceAll(RegExp(r'\s+'), '').toUpperCase();

  /// Geçerli biçim: TR + 24 rakam (2 kontrol + 22 BBAN = 26 karakter) ve mod-97 doğru.
  static bool isValid(String raw) {
    final value = normalize(raw);
    if (!RegExp(r'^TR\d{24}$').hasMatch(value)) return false;
    final rearranged = '${value.substring(4)}${value.substring(0, 4)}';
    return _mod97(rearranged) == 1;
  }

  /// BBAN (22 karakter) için standart mod-97 kontrol basamakları.
  static String checkDigits(String bban22) {
    final remainder = _mod97('${bban22}TR00');
    final check = 98 - remainder;
    return check.toString().padLeft(2, '0');
  }

  /// Oyuncunun belirli bir bankadaki hesabı için deterministic IBAN.
  static String ibanFor({required int seed, required String bankId}) {
    final code = bankCodes[bankId] ?? '00000';
    final account = ((seed.abs() * 2654435761 + _fnv(bankId)) % 100000000).toString().padLeft(8, '0');
    final bban = '${code}0$account'.padRight(22, '0');
    return 'TR${checkDigits(bban)}$bban';
  }

  /// Bir kişi (NPC) veya dış alıcı için deterministic alıcı IBAN'ı.
  static String recipientIban(String recipientKey) {
    final code = const ['00061', '00134', '00207', '00099'][_fnv(recipientKey) % 4];
    final digits = (_fnv('acct:$recipientKey') % 100000000).toString().padLeft(8, '0');
    final tail = (_fnv('tail:$recipientKey') % 100000000).toString().padLeft(8, '0');
    final bban = '${code}0$digits$tail';
    return 'TR${checkDigits(bban)}$bban';
  }

  /// IBAN sahibi banka (bizim üç bankamızdan biri) ise banka kimliği.
  static String? ownBankIdFromIban(String raw) {
    final value = normalize(raw);
    if (value.length < 9) return null;
    final code = value.substring(4, 9);
    for (final entry in bankCodes.entries) {
      if (entry.value == code) return entry.key;
    }
    return null;
  }

  /// Görüntü için 4'lü gruplar: TR12 3456 7890 ...
  static String format(String raw) {
    final value = normalize(raw);
    final buffer = StringBuffer();
    for (var i = 0; i < value.length; i += 4) {
      if (i > 0) buffer.write(' ');
      buffer.write(value.substring(i, i + 4 > value.length ? value.length : i + 4));
    }
    return buffer.toString();
  }

  static int _mod97(String input) {
    final numeric = input.replaceAllMapped(RegExp(r'[A-Z]'), (m) => '${m.group(0)!.codeUnitAt(0) - 55}');
    var remainder = 0;
    for (final code in numeric.codeUnits) {
      remainder = (remainder * 10 + (code - 48)) % 97;
    }
    return remainder;
  }

  static int _fnv(String input) {
    var hash = 0x811c9dc5;
    for (final code in input.codeUnits) {
      hash ^= code;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash;
  }
}
