import '../content/content_models.dart';
import '../entities/game_state.dart';
import '../entities/social.dart';

/// Sosyal sistem yardımcıları: NPC durumları, kategori etiketleri ve son mesajlar.
abstract final class SocialOps {
  static const categoryOrder = ['aile', 'sosyal', 'tanidik', 'sirket', 'banka', 'ticaret', 'musteri', 'emlak', 'otomobil'];

  static const categoryLabels = {
    'aile': 'Aile',
    'sosyal': 'Sosyal',
    'tanidik': 'Tanıdıklar',
    'sirket': 'Şirket',
    'banka': 'Banka',
    'ticaret': 'Ticaret',
    'musteri': 'Müşteriler',
    'emlak': 'Emlak',
    'otomobil': 'Otomobil',
  };

  static String categoryLabel(String key) => categoryLabels[key] ?? key;

  /// Çekirdek NPC veya Excel evrenindeki NPC tanımı.
  static NpcDef? npcDef(GameContent content, String id) => content.npcOrUniverse(id);

  /// Excel evrenindeki NPC'ler ancak tanışıldıktan sonra (durumda kaydı
  /// oluşturulduktan sonra) listelenir; çekirdek NPC'ler zaten tanıdıktır.
  static bool isMet(GameState state, GameContent content, String id) {
    if (content.npcsById.containsKey(id)) return true;
    return state.social.npcs.containsKey(id);
  }

  /// Sohbet/kişiler listesinde görünecek NPC'ler: çekirdek tanıdıklar +
  /// tanışılmış evren NPC'leri.
  static List<NpcDef> visibleNpcs(GameContent content, GameState state) {
    final list = [...content.npcs];
    for (final id in state.social.npcs.keys) {
      if (content.npcsById.containsKey(id)) continue;
      final def = content.universeById[id];
      if (def != null) list.add(def);
    }
    return list;
  }

  /// Henüz tanışılmamış evren NPC'lerinden deterministik bir seçki.
  static List<NpcDef> strangers(GameContent content, GameState state, {int count = 5, int page = 0}) {
    final unmet = content.universeNpcs
        .where((n) => !state.social.npcs.containsKey(n.id) && !content.npcsById.containsKey(n.id))
        .toList();
    if (unmet.isEmpty) return const [];
    final start = ((state.seed.abs() + state.currentDayNumber * 17 + page * 29) % unmet.length);
    final result = <NpcDef>[];
    for (var i = 0; i < count && i < unmet.length; i++) {
      result.add(unmet[(start + i) % unmet.length]);
    }
    return result;
  }

  /// Var olan durumu döndürür; yoksa içerikteki varsayılanlarla geçici bir görünüm üretir.
  static NpcState viewNpc(GameState state, NpcDef def) {
    return state.social.npcs[def.id] ??
        NpcState(
          id: def.id,
          trust: def.defaultTrust,
          relationship: def.defaultRelationship,
          loyalty: def.defaultLoyalty,
        );
  }

  /// NPC durumunu kayda ekler (yoksa varsayılanlarla oluşturur).
  static NpcState ensureNpc(GameState state, NpcDef def) {
    return state.social.npcs.putIfAbsent(
      def.id,
      () => NpcState(
        id: def.id,
        trust: def.defaultTrust,
        relationship: def.defaultRelationship,
        loyalty: def.defaultLoyalty,
      ),
    );
  }

  static List<NpcDef> npcsInCategory(GameContent content, String category) {
    return content.npcs.where((n) => n.category == category).toList();
  }

  static ChatMessage? lastMessage(GameState state, String npcId) {
    for (var i = state.social.messages.length - 1; i >= 0; i--) {
      final m = state.social.messages[i];
      if (m.npcId == npcId) return m;
    }
    return null;
  }

  /// Yeni sohbet mesajı ekler; toplam mesaj sayısını sınırlar.
  static void appendMessage(GameState state, ChatMessage message, {int maxMessages = 300}) {
    state.social.messages.add(message);
    if (state.social.messages.length > maxMessages) {
      state.social.messages.removeRange(0, state.social.messages.length - maxMessages);
    }
  }
}
