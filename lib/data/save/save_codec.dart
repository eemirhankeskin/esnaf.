import 'dart:convert';

import '../../domain/entities/game_state.dart';
import '../../domain/finance/ledger.dart';
import '../../domain/repositories/game_repositories.dart';

/// Kayıt başlıklarını kodlar, kontrol toplamını doğrular ve sürüm migrasyonlarını yönetir.
abstract final class SaveCodec {
  static const int currentFormatVersion = 1;

  static Map<int, Map<String, dynamic> Function(Map<String, dynamic>)> _migrations = {};

  /// Testlerde migrasyon akışını doğrulamak için kullanılabilir.
  static set testMigrations(Map<int, Map<String, dynamic> Function(Map<String, dynamic>)> value) {
    _migrations = value;
  }

  static String canonicalJson(Object? value) {
    if (value is Map) {
      final keys = value.keys.map((k) => k.toString()).toList()..sort();
      return '{${keys.map((k) => '${jsonEncode(k)}:${canonicalJson(value[k])}').join(',')}}';
    }
    if (value is List) {
      return '[${value.map(canonicalJson).join(',')}]';
    }
    return jsonEncode(value);
  }

  static int fnv1a(String text) {
    var hash = 0x811C9DC5;
    for (final unit in text.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash & 0xFFFFFFFF;
  }

  static String checksumOf(Map<String, dynamic> stateJson) =>
      fnv1a(canonicalJson(stateJson)).toRadixString(16).padLeft(8, '0');

  static String encodeHead(GameState state) {
    final stateJson = state.toJson();
    return jsonEncode({
      'formatVersion': currentFormatVersion,
      'revision': state.revision,
      'checksum': checksumOf(stateJson),
      'state': stateJson,
    });
  }

  static GameState decodeHead(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) throw const SaveException('Kayıt başlığı okunamadı.');
    var head = Map<String, dynamic>.from(decoded);
    final version = (head['formatVersion'] as num?)?.round() ?? 0;
    if (version != currentFormatVersion) {
      head = _migrate(head, from: version, to: currentFormatVersion);
    }

    final stateRaw = head['state'];
    if (stateRaw is! Map) throw const SaveException('Kayıt durumu eksik.');
    final stateJson = Map<String, dynamic>.from(stateRaw);
    final expected = head['checksum'];
    if (expected is! String || expected != checksumOf(stateJson)) {
      throw const SaveException('Kayıt bütünlüğü doğrulanamadı (kontrol toplamı uyuşmuyor).');
    }

    final stateVersion = (stateJson['stateVersion'] as num?)?.round();
    if (stateVersion != GameState.stateVersion) {
      throw SaveException('Kayıt durum sürümü desteklenmiyor: $stateVersion');
    }
    if ((stateJson['contentVersion'] as num?)?.round() != null &&
        (stateJson['contentVersion'] as num?)?.round() != GameState.contentVersion) {
      throw const SaveException('Kayıt içerik sürümü bu uygulamayla uyumlu değil.');
    }

    final GameState state;
    try {
      state = GameState.fromJson(stateJson);
      LedgerMath.assertBalanced(state);
    } catch (e) {
      throw SaveException('Kayıt doğrulanamadı: $e');
    }
    if (state.revision != (head['revision'] as num?)?.round() && (head['revision'] as num?)?.round() != null) {
      throw const SaveException('Kayıt revizyonu tutarsız.');
    }
    return state;
  }

  static Map<String, dynamic> _migrate(Map<String, dynamic> head, {required int from, required int to}) {
    if (from > to) {
      throw SaveException('Kayıt daha yeni bir uygulama sürümüyle oluşturulmuş (v$from). Lütfen uygulamayı güncelle.');
    }
    var current = from;
    var result = head;
    while (current < to) {
      final next = current + 1;
      final migrate = _migrations[next];
      if (migrate == null) {
        throw SaveException('Kayıt sürümü $current → $next için migrasyon tanımlı değil.');
      }
      final migrated = migrate(Map<String, dynamic>.from(result));
      result = {...migrated, 'formatVersion': next};
      current = next;
    }
    return result;
  }

  static int? peekRevision(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map && (decoded['formatVersion'] as num?)?.round() == currentFormatVersion) {
        return (decoded['revision'] as num?)?.round();
      }
    } catch (_) {
      // Bozuk kayıt: çağıran yedek başlığı deneyecek.
    }
    return null;
  }
}
