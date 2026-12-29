int _i(Map<String, dynamic> j, String k, [int fallback = 0]) => (j[k] as num?)?.round() ?? fallback;

class NpcMemory {
  NpcMemory({required this.day, required this.text, this.kind = 'note'});

  int day;
  String text;
  String kind;

  Map<String, dynamic> toJson() => {'day': day, 'text': text, 'kind': kind};

  factory NpcMemory.fromJson(Map<String, dynamic> j) => NpcMemory(
        day: _i(j, 'day'),
        text: j['text'] as String,
        kind: j['kind'] as String? ?? 'note',
      );
}

class NpcState {
  NpcState({
    required this.id,
    required this.trust,
    required this.relationship,
    required this.loyalty,
    this.lastInteractionDay = 0,
    List<NpcMemory>? memories,
    Map<String, int>? topicLastUsedAt,
  })  : memories = memories ?? [],
        topicLastUsedAt = topicLastUsedAt ?? {};

  final String id;
  int trust;
  int relationship;
  int loyalty;
  int lastInteractionDay;
  List<NpcMemory> memories;

  /// Konu bazlı bekleme süresi takibi: topicId -> son kullanıldığı gün.
  Map<String, int> topicLastUsedAt;

  void addMemory(NpcMemory memory) {
    memories.add(memory);
    if (memories.length > 10) memories.removeRange(0, memories.length - 10);
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'trust': trust,
        'relationship': relationship,
        'loyalty': loyalty,
        'lastInteractionDay': lastInteractionDay,
        'memories': memories.map((e) => e.toJson()).toList(),
        'topicLastUsedAt': topicLastUsedAt,
      };

  factory NpcState.fromJson(Map<String, dynamic> j) => NpcState(
        id: j['id'] as String,
        trust: _i(j, 'trust', 50),
        relationship: _i(j, 'relationship', 50),
        loyalty: _i(j, 'loyalty', 50),
        lastInteractionDay: _i(j, 'lastInteractionDay'),
        memories: ((j['memories'] as List?) ?? const [])
            .map((e) => NpcMemory.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        topicLastUsedAt: ((j['topicLastUsedAt'] as Map?) ?? const {})
            .map((k, v) => MapEntry(k as String, (v as num).round())),
      );
}

class ChatMessage {
  ChatMessage({required this.id, required this.npcId, required this.fromPlayer, required this.text, required this.day});

  final String id;
  final String npcId;
  final bool fromPlayer;
  final String text;
  final int day;

  Map<String, dynamic> toJson() => {'id': id, 'npcId': npcId, 'fromPlayer': fromPlayer, 'text': text, 'day': day};

  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
        id: j['id'] as String,
        npcId: j['npcId'] as String,
        fromPlayer: j['fromPlayer'] as bool,
        text: j['text'] as String,
        day: _i(j, 'day'),
      );
}

class PlayerState {
  PlayerState({
    required this.name,
    required this.energy,
    required this.morale,
    required this.socialNeed,
    required this.timeSlotsLeft,
  });

  static const int maxTimeSlots = 4;

  factory PlayerState.initial() => PlayerState(name: 'Patron', energy: 80, morale: 70, socialNeed: 60, timeSlotsLeft: maxTimeSlots);

  String name;
  int energy;
  int morale;

  /// Sosyal ihtiyaç tatmini: 100 = tamamen tatmin, 0 = tamamen yalnız.
  int socialNeed;

  /// Bugün kalan serbest zaman bloğu (en fazla 4).
  int timeSlotsLeft;

  Map<String, dynamic> toJson() => {
        'name': name,
        'energy': energy,
        'morale': morale,
        'socialNeed': socialNeed,
        'timeSlotsLeft': timeSlotsLeft,
      };

  factory PlayerState.fromJson(Map<String, dynamic>? j) {
    if (j == null) return PlayerState.initial();
    return PlayerState(
      name: j['name'] as String? ?? 'Patron',
      energy: _i(j, 'energy', 80),
      morale: _i(j, 'morale', 70),
      socialNeed: _i(j, 'socialNeed', 60),
      timeSlotsLeft: _i(j, 'timeSlotsLeft', maxTimeSlots),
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
