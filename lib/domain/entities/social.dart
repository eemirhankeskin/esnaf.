import '../../core/game_clock.dart';

int _i(Map<String, dynamic> j, String k, [int fallback = 0]) => (j[k] as num?)?.round() ?? fallback;

class NpcMemory {
  NpcMemory({required this.day, required this.text, this.kind = 'note', this.importance = 30});

  int day;
  String text;
  String kind;

  /// Önem puanı 0–100. Düşük önemli anılar zamanla silinir, yüksek olanlar kalıcıdır.
  int importance;

  Map<String, dynamic> toJson() => {'day': day, 'text': text, 'kind': kind, 'importance': importance};

  factory NpcMemory.fromJson(Map<String, dynamic> j) => NpcMemory(
        day: _i(j, 'day'),
        text: j['text'] as String,
        kind: j['kind'] as String? ?? 'note',
        importance: _i(j, 'importance', 30),
      );
}

class NpcState {
  NpcState({
    required this.id,
    required this.trust,
    required this.relationship,
    required this.loyalty,
    this.lastInteractionDay = 0,
    this.needLevel = 20,
    this.lastProactiveDay = 0,
    List<NpcMemory>? memories,
    Map<String, int>? topicLastUsedAt,
  })  : memories = memories ?? [],
        topicLastUsedAt = topicLastUsedAt ?? {};

  final String id;
  int trust;
  int relationship;
  int loyalty;
  int lastInteractionDay;

  /// NPC'nin güncel ihtiyaç/hedef gerilimi 0–100. Utility AI eylem puanını bu belirler.
  int needLevel;

  /// NPC'nin en son kendiliğinden mesaj attığı 1 tabanlı oyun günü.
  int lastProactiveDay;
  List<NpcMemory> memories;

  /// Konu bazlı bekleme süresi takibi: topicId -> son kullanıldığı gün.
  Map<String, int> topicLastUsedAt;

  void addMemory(NpcMemory memory) {
    memories.add(memory);
    pruneMemories(memory.day);
  }

  /// Önem ve yaşa göre anı temizliği: önemsiz eski anılar silinir, en fazla 12 anı tutulur.
  void pruneMemories(int currentDay) {
    memories.removeWhere((m) {
      final age = currentDay - m.day;
      return (age >= 120 && m.importance < 70) || (age >= 60 && m.importance < 35);
    });
    while (memories.length > 12) {
      var weakest = 0;
      for (var i = 1; i < memories.length; i++) {
        final a = memories[i];
        final b = memories[weakest];
        if (a.importance < b.importance || (a.importance == b.importance && a.day < b.day)) weakest = i;
      }
      memories.removeAt(weakest);
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'trust': trust,
        'relationship': relationship,
        'loyalty': loyalty,
        'lastInteractionDay': lastInteractionDay,
        'needLevel': needLevel,
        'lastProactiveDay': lastProactiveDay,
        'memories': memories.map((e) => e.toJson()).toList(),
        'topicLastUsedAt': topicLastUsedAt,
      };

  factory NpcState.fromJson(Map<String, dynamic> j) => NpcState(
        id: j['id'] as String,
        trust: _i(j, 'trust', 50),
        relationship: _i(j, 'relationship', 50),
        loyalty: _i(j, 'loyalty', 50),
        lastInteractionDay: _i(j, 'lastInteractionDay'),
        needLevel: _i(j, 'needLevel', 20),
        lastProactiveDay: _i(j, 'lastProactiveDay'),
        memories: ((j['memories'] as List?) ?? const [])
            .map((e) => NpcMemory.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        topicLastUsedAt: ((j['topicLastUsedAt'] as Map?) ?? const {})
            .map((k, v) => MapEntry(k as String, (v as num).round())),
      );
}

class ChatMessage {
  ChatMessage({
    required this.id,
    required this.npcId,
    required this.fromPlayer,
    required this.text,
    required this.day,
    this.read = true,
    this.proactive = false,
    this.actionKind,
    this.actionData,
    this.actionDone = false,
  });

  final String id;
  final String npcId;
  final bool fromPlayer;
  final String text;
  final int day;

  /// NPC'nin kendiliğinden attığı mesajlar oyuncu sohbeti açana dek okunmamış sayılır.
  bool read;
  final bool proactive;

  /// Mesaja bağlı işlem (ör. `order`, `discount`); [actionData] parametreleri ve buton etiketini taşır.
  final String? actionKind;
  final Map<String, dynamic>? actionData;
  bool actionDone;

  bool get hasAction => actionKind != null && !fromPlayer;

  Map<String, dynamic> toJson() => {
        'id': id,
        'npcId': npcId,
        'fromPlayer': fromPlayer,
        'text': text,
        'day': day,
        'read': read,
        'proactive': proactive,
        if (actionKind != null) 'actionKind': actionKind,
        if (actionData != null) 'actionData': actionData,
        'actionDone': actionDone,
      };

  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
        id: j['id'] as String,
        npcId: j['npcId'] as String,
        fromPlayer: j['fromPlayer'] as bool,
        text: j['text'] as String,
        day: _i(j, 'day'),
        read: j['read'] as bool? ?? true,
        proactive: j['proactive'] as bool? ?? false,
        actionKind: j['actionKind'] as String?,
        actionData: j['actionData'] is Map ? Map<String, dynamic>.from(j['actionData'] as Map) : null,
        actionDone: j['actionDone'] as bool? ?? false,
      );
}

class PlayerState {
  PlayerState({
    required this.name,
    required this.energy,
    required this.morale,
    required this.socialNeed,
    required this.timeSlotsLeft,
    this.lastSleepMinutes = 480,
    this.firstName = '',
    this.lastName = '',
    this.birthDate = '',
  });

  static const int maxTimeSlots = 4;

  factory PlayerState.initial() => PlayerState(name: 'Patron', energy: 80, morale: 70, socialNeed: 60, timeSlotsLeft: maxTimeSlots);

  String name;
  int energy;
  int morale;

  /// Oyun başında girilen ad ve soyad; bir kez belirlenir ve değiştirilemez.
  String firstName;
  String lastName;

  /// Doğum tarihi ISO biçiminde (yyyy-MM-dd); eski kayıtlarda boş olabilir.
  String birthDate;

  bool get hasName => firstName.trim().isNotEmpty && lastName.trim().isNotEmpty;

  bool get hasIdentity => hasName && birthDateTime != null;

  /// Görünen tam ad: ad + soyad girildiyse o, eski kayıtlarda name.
  String get fullName => hasName ? '${firstName.trim()} ${lastName.trim()}' : name;

  DateTime? get birthDateTime {
    final raw = birthDate.trim();
    if (raw.isEmpty) return null;
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return null;
    return DateTime.utc(parsed.year, parsed.month, parsed.day);
  }

  int? ageAt(DateTime date) {
    final b = birthDateTime;
    if (b == null) return null;
    var age = date.year - b.year;
    if (date.month < b.month || (date.month == b.month && date.day < b.day)) age--;
    return age;
  }

  String get birthDateLabel {
    final b = birthDateTime;
    if (b == null) return '';
    return '${b.day} ${GameClock.monthNames[b.month - 1]} ${b.year}';
  }

  /// Sosyal ihtiyaç tatmini: 100 = tamamen tatmin, 0 = tamamen yalnız.
  int socialNeed;

  /// Bugün kalan serbest zaman bloğu (en fazla 4).
  int timeSlotsLeft;

  /// Son uykunun süresi (dakika). 420 dk (7 sa) altı işte verimi düşürür.
  int lastSleepMinutes;

  Map<String, dynamic> toJson() => {
        'name': name,
        'energy': energy,
        'morale': morale,
        'socialNeed': socialNeed,
        'timeSlotsLeft': timeSlotsLeft,
        'lastSleepMinutes': lastSleepMinutes,
        'firstName': firstName,
        'lastName': lastName,
        'birthDate': birthDate,
      };

  factory PlayerState.fromJson(Map<String, dynamic>? j) {
    if (j == null) return PlayerState.initial();
    return PlayerState(
      name: j['name'] as String? ?? 'Patron',
      energy: _i(j, 'energy', 80),
      morale: _i(j, 'morale', 70),
      socialNeed: _i(j, 'socialNeed', 60),
      timeSlotsLeft: _i(j, 'timeSlotsLeft', maxTimeSlots),
      lastSleepMinutes: _i(j, 'lastSleepMinutes', 480),
      firstName: j['firstName'] as String? ?? '',
      lastName: j['lastName'] as String? ?? '',
      birthDate: j['birthDate'] as String? ?? '',
    );
  }
}

class SocialState {
  SocialState({required this.player, required this.npcs, required this.messages});

  factory SocialState.empty() => SocialState(player: PlayerState.initial(), npcs: {}, messages: []);

  PlayerState player;
  Map<String, NpcState> npcs;
  List<ChatMessage> messages;

  List<ChatMessage> messagesFor(String npcId) => messages.where((m) => m.npcId == npcId).toList();

  int unreadFor(String npcId) => messages.where((m) => m.npcId == npcId && !m.fromPlayer && !m.read).length;

  int get totalUnreadMessages => messages.where((m) => !m.fromPlayer && !m.read).length;

  Map<String, dynamic> toJson() => {
        'player': player.toJson(),
        'npcs': {for (final e in npcs.entries) e.key: e.value.toJson()},
        'messages': messages.map((e) => e.toJson()).toList(),
      };

  factory SocialState.fromJson(Map<String, dynamic>? j) {
    if (j == null) return SocialState.empty();
    final rawNpcs = (j['npcs'] as Map?) ?? const {};
    final rawMessages = (j['messages'] as List?) ?? const [];
    return SocialState(
      player: PlayerState.fromJson(j['player'] is Map ? Map<String, dynamic>.from(j['player'] as Map) : null),
      npcs: rawNpcs.map((k, v) => MapEntry(k as String, NpcState.fromJson(Map<String, dynamic>.from(v as Map)))),
      messages: rawMessages.map((e) => ChatMessage.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
    );
  }
}
