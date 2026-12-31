int _oi(Map<String, dynamic> j, String k, [int fallback = 0]) => (j[k] as num?)?.round() ?? fallback;

/// Telefon ana ekranındaki bir uygulama/widget yerleşimi.
class OsHomeItem {
  OsHomeItem({required this.key, required this.page, required this.col, required this.row});

  /// `app:<id>` veya `widget:<id>`.
  String key;
  int page;
  int col;
  int row;

  String get kind => key.startsWith('widget:') ? 'widget' : 'app';
  String get refId => key.substring(key.indexOf(':') + 1);

  int get w => _sizeOf(key);
  int get h => _sizeOf(key);

  Map<String, dynamic> toJson() => {'key': key, 'page': page, 'col': col, 'row': row};

  factory OsHomeItem.fromJson(Map<String, dynamic> j) => OsHomeItem(
        key: j['key'] as String,
        page: _oi(j, 'page'),
        col: _oi(j, 'col'),
        row: _oi(j, 'row'),
      );
}

int _sizeOf(String key) {
  if (key == 'widget:day' || key == 'widget:weather') return 2;
  return 1;
}

/// Uygulama kurulumları, widget'lar ve ana ekran ızgarası (4 sütun x 4 satır).
class OsLayoutState {
  OsLayoutState({
    List<String>? installedApps,
    List<String>? installedWidgets,
    List<OsHomeItem>? items,
  })  : installedApps = installedApps ?? [],
        installedWidgets = installedWidgets ?? [],
        items = items ?? [];

  static const int columns = 4;
  static const int rows = 4;
  static const int dayWidgetFixedCol = 0;
  static const int dayWidgetFixedRow = 0;

  static const systemApps = [
    'appmarket',
    'phone',
    'mail',
    'kamera',
    'takvim',
    'notlar',
    'borsa',
    'safari',
    'settings',
    'saglik',
  ];

  static const nonSystemApps = [
    'network',
    'whatsapp',
    'classifieds',
    'bank_tarim',
    'bank_netpara',
    'bank_emek',
    'tube',
    'garage',
    'company',
    'market',
    'employees',
    'life',
    'edevlet',
    'harita',
    'isim',
    'istanbulkart',
    'taksigo',
  ];

  static const allApps = [...systemApps, ...nonSystemApps];

  /// Dock'ta sabit duran sistem uygulamaları ızgarada ayrıca gösterilmez.
  static const dockApps = {'phone', 'mail', 'safari', 'settings'};

  List<String> installedApps;
  List<String> installedWidgets;
  List<OsHomeItem> items;

  bool isSystemApp(String id) => systemApps.contains(id);
  bool isInstalled(String id) => installedApps.contains(id);
  bool hasWidget(String id) => installedWidgets.contains(id);

  OsHomeItem? itemFor(String key) {
    for (final i in items) {
      if (i.key == key) return i;
    }
    return null;
  }

  List<String> get itemKeys => items.map((i) => i.key).toList();

  int get pageCount {
    var maxPage = 0;
    for (final i in items) {
      if (i.page > maxPage) maxPage = i.page;
    }
    final pages = maxPage + 1;
    return pages < 2 ? 2 : pages;
  }

  Map<String, dynamic> toJson() => {
        'installedApps': installedApps,
        'installedWidgets': installedWidgets,
        'items': items.map((e) => e.toJson()).toList(),
      };

  factory OsLayoutState.fromJson(Map<String, dynamic>? j) {
    if (j == null) return OsLayoutState.fresh();
    final apps = ((j['installedApps'] as List?) ?? const []).cast<String>().toList();
    final widgets = ((j['installedWidgets'] as List?) ?? const []).cast<String>().toList();
    final items = ((j['items'] as List?) ?? const [])
        .map((e) => OsHomeItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    return OsLayoutState(installedApps: apps, installedWidgets: widgets, items: items);
  }

  /// Yeni oyun: yalnızca sistem uygulamaları + Gün (sabit) ve Hava Durumu widget'ları.
  factory OsLayoutState.fresh() {
    final layout = OsLayoutState(
      installedApps: [...systemApps],
      installedWidgets: ['day', 'weather'],
    );
    layout.items.add(OsHomeItem(key: 'widget:day', page: 0, col: 0, row: 0));
    layout.items.add(OsHomeItem(key: 'widget:weather', page: 1, col: 0, row: 0));
    for (final id in systemApps) {
      _placeApp(layout, id);
    }
    return layout;
  }

  /// Eski kayıt uyumu: tüm uygulamalar yüklü kabul edilir.
  factory OsLayoutState.legacyAll() {
    final layout = OsLayoutState(
      installedApps: [...allApps],
      installedWidgets: ['day', 'weather'],
    );
    layout.items.add(OsHomeItem(key: 'widget:day', page: 0, col: 0, row: 0));
    layout.items.add(OsHomeItem(key: 'widget:weather', page: 1, col: 0, row: 0));
    for (final id in allApps) {
      _placeApp(layout, id);
    }
    return layout;
  }

  /// Çakışan/eksik yerleşimi onarır; sistem widget'ını sabit konuma getirir.
  void normalize() {
    final seen = <String>{};
    items.removeWhere((i) => !seen.add(i.key));
    if (!installedWidgets.contains('day')) installedWidgets.insert(0, 'day');
    if (itemFor('widget:day') == null) {
      final slot = _firstSlot(this, 2);
      if (slot != null) {
        items.add(OsHomeItem(key: 'widget:day', page: slot.$1, col: slot.$2, row: slot.$3));
      }
    }
    for (final item in List<OsHomeItem>.from(items)) {
      if (item.key == 'widget:day') continue;
      final valid = item.kind == 'widget'
          ? installedWidgets.contains(item.refId)
          : installedApps.contains(item.refId);
      if (!valid || !_fits(this, item, ignore: item.key)) {
        items.remove(item);
      }
    }
    // Kurulu olup yerleşimi olmayanları yerleştir.
    for (final w in installedWidgets) {
      if (itemFor('widget:$w') != null) continue;
      final item = _firstSlot(this, _sizeOf('widget:$w'));
      if (item != null) items.add(OsHomeItem(key: 'widget:$w', page: item.$1, col: item.$2, row: item.$3));
    }
    for (final id in installedApps) {
      if (itemFor('app:$id') != null) continue;
      _placeApp(this, id);
    }
  }

  static void _placeApp(OsLayoutState layout, String id) {
    if (dockApps.contains(id)) return;
    final exist = layout.itemFor('app:$id');
    if (exist != null) return;
    final slot = _firstSlot(layout, 1);
    if (slot == null) return;
    layout.items.add(OsHomeItem(key: 'app:$id', page: slot.$1, col: slot.$2, row: slot.$3));
  }

  static bool _fits(OsLayoutState layout, OsHomeItem candidate, {String? ignore}) {
    if (candidate.col < 0 || candidate.row < 0) return false;
    if (candidate.col + candidate.w > columns || candidate.row + candidate.h > rows) return false;
    for (final other in layout.items) {
      if (other.key == candidate.key || other.key == ignore) continue;
      if (other.page != candidate.page) continue;
      final overlap = candidate.col < other.col + other.w &&
          candidate.col + candidate.w > other.col &&
          candidate.row < other.row + other.h &&
          candidate.row + candidate.h > other.row;
      if (overlap) return false;
    }
    return true;
  }

  static (int, int, int)? _firstSlot(OsLayoutState layout, int size) {
    final pageCount = layout.pageCount;
    for (var page = 0; page < pageCount; page++) {
      for (var row = 0; row <= rows - size; row++) {
        for (var col = 0; col <= columns - size; col++) {
          final probe = _ProbeItem(page: page, col: col, row: row, size: size);
          if (_fitsProbe(layout, probe)) return (page, col, row);
        }
      }
    }
    return (pageCount, 0, 0);
  }

  static bool _fitsProbe(OsLayoutState layout, _ProbeItem p) {
    if (p.col + p.size > columns || p.row + p.size > rows) return false;
    for (final other in layout.items) {
      if (other.page != p.page) continue;
      final overlap = p.col < other.col + other.w &&
          p.col + p.size > other.col &&
          p.row < other.row + other.h &&
          p.row + p.size > other.row;
      if (overlap) return false;
    }
    return true;
  }

  /// Uygulama kurar; zaten kuruluysa false döner.
  bool installApp(String id) {
    if (installedApps.contains(id)) return false;
    installedApps.add(id);
    _placeApp(this, id);
    return true;
  }

  bool uninstallApp(String id) {
    if (isSystemApp(id) || !installedApps.contains(id)) return false;
    installedApps.remove(id);
    items.removeWhere((i) => i.key == 'app:$id');
    return true;
  }

  bool installWidget(String id) {
    if (installedWidgets.contains(id)) return false;
    installedWidgets.add(id);
    final size = _sizeOf('widget:$id');
    final slot = _firstSlot(this, size);
    if (slot != null) {
      items.add(OsHomeItem(key: 'widget:$id', page: slot.$1, col: slot.$2, row: slot.$3));
    }
    return true;
  }

  bool uninstallWidget(String id) {
    if (id == 'day' || !installedWidgets.contains(id)) return false;
    installedWidgets.remove(id);
    items.removeWhere((i) => i.key == 'widget:$id');
    return true;
  }

  /// Bir öğeyi hedef hücreye taşır; uygun değilse false.
  bool moveItem(String key, int page, int col, int row) {
    final item = itemFor(key);
    if (item == null) return false;
    if (col < 0 || row < 0 || page < 0) return false;
    if (col + item.w > columns || row + item.h > rows) return false;
    final old = (item.page, item.col, item.row);
    OsHomeItem? other;
    for (final o in items) {
      if (o.key == key || o.page != page) continue;
      final overlap = col < o.col + o.w && col + item.w > o.col && row < o.row + o.h && row + item.h > o.row;
      if (overlap) {
        other = o;
        break;
      }
    }
    if (other != null) {
      if (other.w != item.w || other.h != item.h) return false;
      final otherNew = OsHomeItem(key: other.key, page: page, col: col, row: row);
      final oldNew = OsHomeItem(key: item.key, page: old.$1, col: old.$2, row: old.$3);
      if (otherNew.col + otherNew.w > columns || otherNew.row + otherNew.h > rows) return false;
      // Swap: diğer öğeyi eski konuma koy.
      if (old.$2 + other.w > columns || old.$3 + other.h > rows) return false;
      // Çakışma kontrolü: geçici olarak ikisini çıkarıp doğrula.
      items.remove(item);
      items.remove(other);
      final ok = _fits(this, otherNew) && _fits(this, oldNew) && _fitsNoOverlap(otherNew, oldNew);
      if (!ok) {
        items.add(item..page = old.$1..col = old.$2..row = old.$3);
        items.add(other);
        return false;
      }
      other.page = old.$1;
      other.col = old.$2;
      other.row = old.$3;
      items.add(other);
      item.page = page;
      item.col = col;
      item.row = row;
      items.add(item);
      return true;
    }
    final moved = OsHomeItem(key: item.key, page: page, col: col, row: row);
    if (!_fits(this, moved, ignore: item.key)) return false;
    item.page = page;
    item.col = col;
    item.row = row;
    return true;
  }

  static bool _fitsNoOverlap(OsHomeItem a, OsHomeItem b) {
    if (a.page != b.page) return true;
    return !(a.col < b.col + b.w && a.col + a.w > b.col && a.row < b.row + b.h && a.row + a.h > b.row);
  }
}

class _ProbeItem {
  const _ProbeItem({required this.page, required this.col, required this.row, required this.size});
  final int page;
  final int col;
  final int row;
  final int size;
}
