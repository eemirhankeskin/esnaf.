import 'dart:convert';
import 'dart:io' show ZLibDecoder;
import 'dart:typed_data';

import '../../domain/content/content_models.dart';

/// `assets/data/npc_universe.xlsx` dosyasını (Excel .xlsx / ZIP+XML) okuyup
/// 5000 kişilik NPC evrenini [NpcDef] listesine çevirir. Excel'de sütunlar
/// başlık adına göre eşlenir; böylece ileride `brand` vb. sütunlar düzenlenebilir.
List<NpcDef> parseNpcUniverseXlsx(Uint8List bytes) {
  final entries = _readZip(bytes);
  final sheetBytes = entries.entries
      .where((e) => e.key.toLowerCase().endsWith('xl/worksheets/sheet1.xml'))
      .map((e) => e.value)
      .firstOrNull;
  if (sheetBytes == null) {
    throw const FormatException('NPC Excel dosyasında çalışma sayfası bulunamadı.');
  }
  final sharedBytes = entries.entries
      .where((e) => e.key.toLowerCase().endsWith('xl/sharedstrings.xml'))
      .map((e) => e.value)
      .firstOrNull;
  final shared = sharedBytes == null
      ? const <String>[]
      : _parseSharedStrings(utf8.decode(sharedBytes, allowMalformed: true));
  final sheetXml = utf8.decode(sheetBytes, allowMalformed: true);
  final rows = _parseSheetRows(sheetXml, shared);
  if (rows.isEmpty) return const [];

  final header = rows.first;
  int findCol(Set<String> aliases) {
    for (final e in header.entries) {
      final key = _normalizeHeader(e.value);
      if (aliases.contains(key)) return e.key;
    }
    return -1;
  }

  final idCol = findCol({'id', 'npcid', 'npci̇d', 'kimlik'});
  final firstCol = findCol({'firstname', 'ad', 'isim'});
  final lastCol = findCol({'lastname', 'soyad'});
  final nameCol = findCol({'name', 'adsoyad', 'isimsoyisim'});
  final jobCol = findCol({'occupation', 'meslek', 'role', 'görev', 'gorev'});
  final groupCol = findCol({'occupationgroup', 'meslekgrubu', 'meslekgrup', 'grup', 'sektör', 'sektor'});
  final brandCol = findCol({'brand', 'marka', 'markaadi', 'markaadı'});
  final phoneCol = findCol({'phone', 'telefon', 'telefonno', 'tel', 'telno', 'telefonnumarasi', 'telefonnumarası'});
  final storyCol = findCol({'story', 'hikaye', 'hikâye', 'bio', 'biyografi', 'hiky'});

  if (idCol < 0 || jobCol < 0) {
    throw const FormatException('NPC Excel başlıkları geçersiz (id ve occupation gerekli).');
  }

  final result = <NpcDef>[];
  for (final row in rows.skip(1)) {
    String get(int col) => col < 0 ? '' : (row[col] ?? '').trim();
    final id = get(idCol);
    if (id.isEmpty) continue;
    var firstName = get(firstCol);
    var lastName = get(lastCol);
    if (firstName.isEmpty && lastName.isEmpty) {
      final full = get(nameCol);
      final parts = full.split(RegExp(r'\s+'));
      if (parts.isNotEmpty) firstName = parts.first;
      if (parts.length > 1) lastName = parts.sublist(1).join(' ');
    }
    final job = get(jobCol);
    final story = get(storyCol);
    result.add(NpcDef.universe(
      id: id,
      firstName: firstName,
      lastName: lastName,
      occupation: job.isEmpty ? 'Esnaf' : job,
      occupationGroup: get(groupCol).isEmpty ? 'Diğer' : get(groupCol),
      brand: get(brandCol),
      phone: get(phoneCol),
      story: story.isEmpty ? '${firstName.trim()} ${lastName.trim()} hakkında henüz bir hikâye eklenmedi.'.trim() : story,
    ));
  }
  return List.unmodifiable(result);
}

String _normalizeHeader(String raw) {
  return raw
      .trim()
      .toLowerCase()
      .replaceAll('ı', 'i')
      .replaceAll('İ', 'i')
      .replaceAll('ş', 's')
      .replaceAll('ğ', 'g')
      .replaceAll('ü', 'u')
      .replaceAll('ö', 'o')
      .replaceAll('ç', 'c')
      .replaceAll(RegExp(r'[\s_\-().]'), '');
}

/// ZIP merkezi dizinini okuyup dosya içeriklerini (ad → bayt) döndürür.
Map<String, Uint8List> _readZip(Uint8List bytes) {
  int findEocd() {
    for (var i = bytes.length - 22; i >= 0; i--) {
      if (bytes[i] == 0x50 && bytes[i + 1] == 0x4b && bytes[i + 2] == 0x05 && bytes[i + 3] == 0x06) return i;
    }
    return -1;
  }

  final eocd = findEocd();
  if (eocd < 0) throw const FormatException('NPC Excel dosyası geçerli bir xlsx değil.');
  final count = bytes[eocd + 10] | (bytes[eocd + 11] << 8);
  final cdOffset = bytes[eocd + 16] | (bytes[eocd + 17] << 8) | (bytes[eocd + 18] << 16) | (bytes[eocd + 19] << 24);
  final entries = <String, Uint8List>{};
  var pos = cdOffset;
  for (var i = 0; i < count; i++) {
    if (pos + 46 > bytes.length) break;
    if (!(bytes[pos] == 0x50 && bytes[pos + 1] == 0x4b && bytes[pos + 2] == 0x01 && bytes[pos + 3] == 0x02)) break;
    final method = bytes[pos + 10] | (bytes[pos + 11] << 8);
    final compSize = bytes[pos + 20] | (bytes[pos + 21] << 8) | (bytes[pos + 22] << 16) | (bytes[pos + 23] << 24);
    final nameLen = bytes[pos + 28] | (bytes[pos + 29] << 8);
    final extraLen = bytes[pos + 30] | (bytes[pos + 31] << 8);
    final commentLen = bytes[pos + 32] | (bytes[pos + 33] << 8);
    final localOff = bytes[pos + 42] | (bytes[pos + 43] << 8) | (bytes[pos + 44] << 16) | (bytes[pos + 45] << 24);
    final name = utf8.decode(bytes.sublist(pos + 46, pos + 46 + nameLen), allowMalformed: true);
    if (localOff + 30 <= bytes.length) {
      final lNameLen = bytes[localOff + 26] | (bytes[localOff + 27] << 8);
      final lExtraLen = bytes[localOff + 28] | (bytes[localOff + 29] << 8);
      final dataStart = localOff + 30 + lNameLen + lExtraLen;
      final dataEnd = dataStart + compSize;
      if (dataEnd <= bytes.length) {
        final raw = bytes.sublist(dataStart, dataEnd);
        try {
          if (method == 0) {
            entries[name] = Uint8List.fromList(raw);
          } else if (method == 8) {
            entries[name] = Uint8List.fromList(ZLibDecoder(raw: true).convert(raw));
          }
        } catch (_) {
          // Bozuk bir giriş diğerlerini engellemesin.
        }
      }
    }
    pos += 46 + nameLen + extraLen + commentLen;
  }
  return entries;
}

String _xmlUnescape(String raw) {
  return raw
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&amp;', '&')
      .replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)))
      .replaceAllMapped(RegExp(r'&#(\d+);'), (m) => String.fromCharCode(int.parse(m.group(1)!)));
}

List<String> _parseSharedStrings(String xml) {
  final result = <String>[];
  for (final m in RegExp(r'<si>([\s\S]*?)</si>').allMatches(xml)) {
    final inner = m.group(1)!;
    final parts = RegExp(r'<t[^>]*>([\s\S]*?)</t>').allMatches(inner).map((t) => _xmlUnescape(t.group(1) ?? ''));
    result.add(parts.join());
  }
  return result;
}

int _colIndex(String letters) {
  var index = 0;
  for (final code in letters.codeUnits) {
    index = index * 26 + (code - 64);
  }
  return index - 1;
}

List<Map<int, String>> _parseSheetRows(String xml, List<String> shared) {
  final rows = <Map<int, String>>[];
  final rowRegex = RegExp(r'<row[^>]*>([\s\S]*?)</row>');
  final cellRegex = RegExp(r'<c([^>]*?)(?:/>|>([\s\S]*?)</c>)');
  final attrRef = RegExp(r'r="([A-Za-z]+)\d+"');
  final attrType = RegExp(r't="([^"]+)"');
  final vRegex = RegExp(r'<v>([\s\S]*?)</v>');
  final tRegex = RegExp(r'<t[^>]*>([\s\S]*?)</t>');
  for (final rm in rowRegex.allMatches(xml)) {
    final rowXml = rm.group(1) ?? '';
    final cells = <int, String>{};
    for (final cm in cellRegex.allMatches(rowXml)) {
      final attrs = cm.group(1) ?? '';
      final inner = cm.group(2) ?? '';
      final ref = attrRef.firstMatch(attrs)?.group(1);
      if (ref == null) continue;
      final col = _colIndex(ref);
      final type = attrType.firstMatch(attrs)?.group(1);
      String value = '';
      if (type == 'inlineStr') {
        value = RegExp(r'<t[^>]*>([\s\S]*?)</t>').allMatches(inner).map((m) => _xmlUnescape(m.group(1) ?? '')).join();
      } else if (type == 's') {
        final v = vRegex.firstMatch(inner)?.group(1);
        final idx = v == null ? -1 : int.tryParse(v.trim()) ?? -1;
        if (idx >= 0 && idx < shared.length) value = shared[idx];
      } else if (type == 'str') {
        final v = vRegex.firstMatch(inner)?.group(1);
        value = v == null ? '' : _xmlUnescape(v);
      } else {
        final v = vRegex.firstMatch(inner)?.group(1);
        value = v == null ? '' : _xmlUnescape(v.trim());
        if (value.isEmpty) {
          value = tRegex.allMatches(inner).map((m) => _xmlUnescape(m.group(1) ?? '')).join();
        }
      }
      cells[col] = value;
    }
    if (cells.isNotEmpty) rows.add(cells);
  }
  return rows;
}
