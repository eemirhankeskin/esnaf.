import '../content/content_models.dart';
import '../entities/game_state.dart';
import '../entities/social.dart';

/// Sosyal sistem yardımcıları: NPC durumları, kategori etiketleri ve son mesajlar.
abstract final class SocialOps {
  static const categoryOrder = ['aile', 'sosyal', 'sirket', 'banka', 'ticaret', 'musteri', 'emlak', 'otomobil'];

  static const categoryLabels = {
    'aile': 'Aile',
    'sosyal': 'Sosyal',
    'sirket': 'Şirket',
    'banka': 'Banka',
    'ticaret': 'Ticaret',
    'musteri': 'Müşteriler',
    'emlak': 'Emlak',
    'otomobil': 'Otomobil',
  };

  static String categoryLabel(String key) => categoryLabels[key] ?? key;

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
