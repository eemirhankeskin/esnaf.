import 'os_layout.dart';

int _i(Map<String, dynamic> j, String k, [int fallback = 0]) => (j[k] as num?)?.round() ?? fallback;

/// Telefonda seçilebilen hazır duvar kâğıdı kimlikleri (UI tarafındaki tanımlarla eşleşir).
const List<String> phoneWallpaperIds = ['lavanta', 'gunbatimi', 'okyanus', 'orman', 'kum', 'gok'];

/// Notlar uygulamasındaki bir not.
class PhoneNote {
  PhoneNote({
    required this.id,
    required this.title,
    required this.body,
    required this.day,
    this.updatedDay = 0,
    this.pinned = false,
  });

  final String id;
  String title;
  String body;

  /// Notun oluşturulduğu 1 tabanlı oyun günü.
  final int day;
  int updatedDay;
  bool pinned;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'body': body,
        'day': day,
        'updatedDay': updatedDay,
        'pinned': pinned,
      };

  factory PhoneNote.fromJson(Map<String, dynamic> j) => PhoneNote(
        id: j['id'] as String,
        title: j['title'] as String? ?? '',
        body: j['body'] as String? ?? '',
        day: _i(j, 'day'),
        updatedDay: _i(j, 'updatedDay'),
        pinned: j['pinned'] as bool? ?? false,
      );
}

/// Bildirim merkezinde gösterilen uygulama bildirimi (ör. banka transferi).
class PhoneNotification {
  PhoneNotification({
    required this.id,
    required this.appId,
    required this.title,
    required this.body,
    required this.day,
    this.read = false,
  });

  final String id;
  final String appId;
  final String title;
  String body;
  final int day;
  bool read;

  Map<String, dynamic> toJson() => {
        'id': id,
        'appId': appId,
        'title': title,
        'body': body,
        'day': day,
        'read': read,
      };

  factory PhoneNotification.fromJson(Map<String, dynamic> j) => PhoneNotification(
        id: j['id'] as String,
        appId: j['appId'] as String? ?? 'settings',
        title: j['title'] as String? ?? '',
        body: j['body'] as String? ?? '',
        day: _i(j, 'day'),
        read: j['read'] as bool? ?? false,
      );
}

/// Kamera uygulamasıyla çekilen ve galeride saklanan fotoğraf.
class PhonePhoto {
  PhonePhoto({required this.id, required this.label, required this.scene, required this.day});

  final String id;
  final String label;

  /// `dukkan`, `vitrin` veya `sokak`.
  final String scene;
  final int day;

  Map<String, dynamic> toJson() => {'id': id, 'label': label, 'scene': scene, 'day': day};

  factory PhonePhoto.fromJson(Map<String, dynamic> j) => PhonePhoto(
        id: j['id'] as String,
        label: j['label'] as String? ?? 'Fotoğraf',
        scene: j['scene'] as String? ?? 'dukkan',
        day: _i(j, 'day'),
      );
}

/// Telefon uygulamasındaki bir sesli arama kaydı.
class PhoneCall {
  PhoneCall({
    required this.id,
    required this.npcId,
    required this.day,
    required this.durationSeconds,
    this.outgoing = true,
    this.missed = false,
  });

  final String id;
  final String npcId;
  final int day;
  int durationSeconds;
  final bool outgoing;
  bool missed;

  Map<String, dynamic> toJson() => {
        'id': id,
        'npcId': npcId,
        'day': day,
        'durationSeconds': durationSeconds,
        'outgoing': outgoing,
        'missed': missed,
      };

  factory PhoneCall.fromJson(Map<String, dynamic> j) => PhoneCall(
        id: j['id'] as String,
        npcId: j['npcId'] as String? ?? '',
        day: _i(j, 'day'),
        durationSeconds: _i(j, 'durationSeconds'),
        outgoing: j['outgoing'] as bool? ?? true,
        missed: j['missed'] as bool? ?? false,
      );
}

/// Telefon işletim sistemi tercihleri ve kişisel verileri.
class PhoneState {
  PhoneState({
    this.wallpaperId = 'lavanta',
    List<PhoneNote>? notes,
    List<PhoneNotification>? notifications,
    List<PhoneCall>? calls,
    List<PhonePhoto>? photos,
    OsLayoutState? layout,
  })  : notes = notes ?? [],
        notifications = notifications ?? [],
        calls = calls ?? [],
        photos = photos ?? [],
        layout = layout ?? OsLayoutState.fresh();

  factory PhoneState.initial() => PhoneState();

  String wallpaperId;
  List<PhoneNote> notes;
  List<PhoneNotification> notifications;
  List<PhoneCall> calls;
  List<PhonePhoto> photos;
  OsLayoutState layout;

  Map<String, dynamic> toJson() => {
        'wallpaperId': wallpaperId,
        'notes': notes.map((e) => e.toJson()).toList(),
        'notifications': notifications.map((e) => e.toJson()).toList(),
        'calls': calls.map((e) => e.toJson()).toList(),
        'photos': photos.map((e) => e.toJson()).toList(),
        'layout': layout.toJson(),
      };

  factory PhoneState.fromJson(Map<String, dynamic>? j) {
    if (j == null) return PhoneState.initial();
    final wallpaper = j['wallpaperId'] as String? ?? 'lavanta';
    return PhoneState(
      wallpaperId: phoneWallpaperIds.contains(wallpaper) ? wallpaper : 'lavanta',
      notes: ((j['notes'] as List?) ?? const [])
          .map((e) => PhoneNote.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      notifications: ((j['notifications'] as List?) ?? const [])
          .map((e) => PhoneNotification.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      calls: ((j['calls'] as List?) ?? const [])
          .map((e) => PhoneCall.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      photos: ((j['photos'] as List?) ?? const [])
          .map((e) => PhonePhoto.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      layout: j['layout'] is Map
          ? OsLayoutState.fromJson(Map<String, dynamic>.from(j['layout'] as Map))
          : OsLayoutState.legacyAll(),
    );
  }
}
