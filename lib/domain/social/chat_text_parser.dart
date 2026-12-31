import '../content/content_models.dart';

class ParsedSupplierOrder {
  const ParsedSupplierOrder({this.productId, this.quantity, this.byCase = false});
  final String? productId;
  final int? quantity;
  final bool byCase;
}

/// Sohbete yazılan doğal Türkçe mesajlardan ürün, miktar ve tutar çıkaran deterministik ayrıştırıcı.
abstract final class ChatTextParser {
  static const _diacritics = {
    'ç': 'c',
    'ğ': 'g',
    'ı': 'i',
    'ö': 'o',
    'ş': 's',
    'ü': 'u',
    'â': 'a',
    'î': 'i',
    'û': 'u',
  };

  static const _stopTokens = {
    'adet', 'tane', 'koli', 'kutu', 'paket', 'istiyorum', 'yarin', 'bugun', 'lutfen',
    'siparis', 'ver', 'verir', 'misin', 'bana', 'gonder', 'getir', 'icin', 'ne', 'kadar',
    'tl', 'lira', 'kredi', 'mevduat', 'yatir', 'cek', 'gun', 'ay',
  };

  static String normalize(String input) {
    final lower = input.replaceAll('İ', 'i').replaceAll('I', 'i').replaceAll('₺', ' tl ').toLowerCase();
    final buf = StringBuffer();
    for (final rune in lower.runes) {
      final ch = String.fromCharCode(rune);
      buf.write(_diacritics[ch] ?? ch);
    }
    return buf.toString();
  }

  static List<String> _tokens(String normalized) =>
      RegExp(r'[a-z0-9]+').allMatches(normalized).map((m) => m.group(0)!).toList();

  static ParsedSupplierOrder parseSupplierOrder(String text, GameContent content) {
    final norm = normalize(text);
    final tokenSet = _tokens(norm).toSet();

    ProductDef? best;
    var bestScore = 0;
    for (final product in content.products) {
      final brandName = content.brandName(product.brandId);
      final productNorm = normalize(brandName.isEmpty ? product.name : '$brandName ${product.name}');
      var score = 0;
      if (norm.contains(productNorm)) {
        score = 100 + productNorm.length;
      } else {
        for (final part in _tokens(productNorm)) {
          if (part.length < 3 && part != 'su') continue;
          if (_stopTokens.contains(part)) continue;
          final probe = part.length > 4 ? part.substring(0, 4) : part;
          final matched = tokenSet.any((t) {
            if (t == part) return true;
            if (t.length < 3) return false;
            if (t.startsWith(probe)) return true;
            final tProbe = t.length > 4 ? t.substring(0, 4) : t;
            return part.startsWith(tProbe);
          });
          if (matched) score += part.length;
        }
      }
      if (score > bestScore) {
        bestScore = score;
        best = product;
      }
    }

    final qtyMatch = RegExp(r'(\d+)\s*(koli|kutu|adet|tane|paket)?').firstMatch(norm);
    final quantity = qtyMatch == null ? null : int.tryParse(qtyMatch.group(1)!);
    final unit = qtyMatch?.group(2);
    final byCase = unit == 'koli';
    return ParsedSupplierOrder(productId: best?.id, quantity: quantity, byCase: byCase);
  }

  /// "10.000 TL", "50 bin", "2,5 milyon" gibi ifadeleri kuruşa çevirir.
  static int? parseTlAmountKurus(String normalized) {
    final re = RegExp(r'(\d+(?:[.,]\d+)?)\s*(bin|milyon)?(?:\s*(tl|lira))?');
    for (final m in re.allMatches(normalized)) {
      final after = normalized.substring(m.end).trimLeft();
      if (after.startsWith('gun') || after.startsWith('ay') || after.startsWith('lik')) continue;
      var raw = m.group(1)!;
      if (raw.contains(',')) {
        raw = raw.replaceAll('.', '').replaceAll(',', '.');
      } else if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(raw)) {
        raw = raw.replaceAll('.', '');
      }
      var value = double.tryParse(raw) ?? 0;
      final suffix = m.group(2);
      if (suffix == 'milyon') {
        value *= 1000000;
      } else if (suffix == 'bin') {
        value *= 1000;
      }
      if (value <= 0) continue;
      return (value * 100).round();
    }
    return null;
  }

  static int? parseDays(String normalized) {
    final m = RegExp(r'(\d+)\s*gun').firstMatch(normalized);
    return m == null ? null : int.tryParse(m.group(1)!);
  }

  static int? parseMonths(String normalized) {
    final m = RegExp(r'(\d+)\s*ay(?:\b|lik)').firstMatch(normalized);
    return m == null ? null : int.tryParse(m.group(1)!);
  }
}
