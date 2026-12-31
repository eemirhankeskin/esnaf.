import 'dart:convert';

import 'package:flutter/services.dart';

import '../../domain/content/content_models.dart';
import '../../domain/repositories/game_repositories.dart';
import 'npc_excel_parser.dart';

/// İçerik JSON dosyalarını paket varlıklarından yükler ve tek seferlik önbelleğe alır.
class JsonContentRepository implements ContentRepository {
  JsonContentRepository({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;
  GameContent? _cached;

  static const _files = [
    'balance',
    'categories',
    'products',
    'brands',
    'suppliers',
    'supplier_offers',
    'segments',
    'locations',
    'properties',
    'bakery',
    'competitors',
    'banks',
    'events',
    'names',
    'new_game',
    'npcs',
    'stocks',
    'cars',
    'jobs',
    'buildings',
  ];

  @override
  Future<GameContent> load() async {
    final cached = _cached;
    if (cached != null) return cached;

    final maps = <String, Map<String, dynamic>>{};
    for (final file in _files) {
      final raw = await _bundle.loadString('assets/data/$file.json');
      final decoded = jsonDecode(raw);
      if (decoded is! Map) throw FormatException('İçerik dosyası nesne değil: $file.json');
      maps[file] = Map<String, dynamic>.from(decoded);
    }

    List<NpcDef> universeNpcs = const [];
    try {
      final data = await _bundle.load('assets/data/npc_universe.xlsx');
      universeNpcs = parseNpcUniverseXlsx(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
    } catch (_) {
      // Excel evreni yoksa/bozuksa çekirdek içerik yine çalışır.
    }

    final content = GameContent.fromMaps(
      universeNpcs: universeNpcs,
      balance: maps['balance']!,
      categories: maps['categories']!,
      products: maps['products']!,
      brands: maps['brands']!,
      suppliers: maps['suppliers']!,
      offerGroups: maps['supplier_offers']!,
      segments: maps['segments']!,
      locations: maps['locations']!,
      properties: maps['properties']!,
      bakery: maps['bakery']!,
      competitors: maps['competitors']!,
      banks: maps['banks']!,
      events: maps['events']!,
      names: maps['names']!,
      newGame: maps['new_game']!,
      npcs: maps['npcs']!,
      stocks: maps['stocks']!,
      cars: maps['cars']!,
      jobs: maps['jobs']!,
      buildings: maps['buildings']!,
    );
    _cached = content;
    return content;
  }
}
