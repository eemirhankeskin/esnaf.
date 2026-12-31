import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/core/game_exception.dart';
import 'package:is_simulasyonu/domain/commands/social_commands.dart';
import 'package:is_simulasyonu/domain/content/content_models.dart';
import 'package:is_simulasyonu/domain/engine/social_engine.dart';
import 'package:is_simulasyonu/domain/social/dialogue_engine.dart';
import 'package:is_simulasyonu/domain/social/social_ops.dart';

import '../test_helpers.dart';

void main() {
  late GameContent content;
  setUpAll(() => content = loadTestContent());

  test('yeni oyunda tüm NPC durumları içerikteki varsayılanlarla başlar', () {
    final game = newTestGame(content);
    expect(game.social.npcs.length, content.npcs.length);
    for (final def in content.npcs) {
      final state = game.social.npcs[def.id]!;
      expect(state.trust, def.defaultTrust, reason: def.id);
      expect(state.relationship, def.defaultRelationship, reason: def.id);
      expect(state.loyalty, def.defaultLoyalty, reason: def.id);
    }
    expect(game.social.player.timeSlotsLeft, 4);
    expect(game.social.messages, isEmpty);
  });

  test('aile sohbeti mesaj, güven, ilişki, hafıza ve bekleme süresi ekler', () {
    final start = newTestGame(content);
    final def = content.npc('npc_anne');
    final out = SocialCommands.sendChatMessage(base: start, content: content, npcId: def.id, optionId: 'zaman');
    final npc = out.state.social.npcs[def.id]!;

    expect(out.state.revision, start.revision + 1);
    expect(out.journal, isEmpty);
    expect(out.state.social.messages.length, 2);
    expect(out.state.social.messages[0].fromPlayer, isTrue);
    expect(out.state.social.messages[1].fromPlayer, isFalse);
    expect(npc.relationship, def.defaultRelationship + 4);
    expect(npc.trust, def.defaultTrust + 2);
    expect(npc.memories.single.text, contains('Hafta sonu'));
    expect(start.social.messages, isEmpty, reason: 'Girdi durumu değişmez');

    // Aynı gün aynı bekleme süreli seçenek tekrar sunulmaz.
    final again = DialogueEngine.optionsFor(state: out.state, content: content, def: def);
    expect(again.any((o) => o.id == 'zaman'), isFalse);
    expect(
      () => SocialCommands.sendChatMessage(base: out.state, content: content, npcId: def.id, optionId: 'zaman'),
      throwsA(isA<GameException>()),
    );
    // Bekleme dolunca (5 gün sonra) seçenek geri gelir.
    final later = out.state.deepCopy();
    later.day += 5;
    final optionsLater = DialogueEngine.optionsFor(state: later, content: content, def: def);
    expect(optionsLater.any((o) => o.id == 'zaman'), isTrue);
  });

  test('müşteri sohbeti fiyat endeksine göre yanıt üretir ve hafızaya yazar', () {
    final game = newTestGame(content);
    final def = content.npc('npc_musteri_mehmet');
    final options = DialogueEngine.optionsFor(state: game, content: content, def: def);
    expect(options.map((o) => o.id), containsAll(['sikayet', 'fiyat', 'deneyim', 'oneri']));
    final out = SocialCommands.sendChatMessage(base: game, content: content, npcId: def.id, optionId: 'fiyat');
    final reply = out.state.social.messages.last.text;
    expect(reply, isNotEmpty);
    final npc = out.state.social.npcs[def.id]!;
    expect(npc.memories.single.kind, 'chat');
    expect(npc.lastInteractionDay, 1);
    expect(out.state.social.player.socialNeed, greaterThan(game.social.player.socialNeed));
  });

  test('bozuk ürün şikâyetini çözmek itibarı ve müşteri memnuniyetini yükseltir', () {
    final game = newTestGame(content).deepCopy();
    final beforeRep = game.company.reputation;
    final beforeSat = game.customers.averageSatisfaction;
    final def = content.npc('npc_musteri_mehmet');
    final out = SocialCommands.sendChatMessage(base: game, content: content, npcId: def.id, optionId: 'sikayet');
    expect(out.state.company.reputation, greaterThan(beforeRep));
    expect(out.state.customers.averageSatisfaction, greaterThan(beforeSat));
    final npc = out.state.social.npcs[def.id]!;
    expect(npc.relationship, def.defaultRelationship + 4);
    expect(npc.memories.single.text, contains('şikâyeti'));
    expect(
      () => SocialCommands.sendChatMessage(base: out.state, content: content, npcId: def.id, optionId: 'sikayet'),
      throwsA(isA<GameException>()),
      reason: '3 günlük bekleme süresi dolmadan tekrar seçilemez',
    );
  });

  test('banka ve tedarikçi sohbeti güncel oyun verisini kullanır', () {
    final game = newTestGame(content);
    final bankDef = content.npc('npc_banka_netpara');
    final bankOptions = DialogueEngine.optionsFor(state: game, content: content, def: bankDef);
    expect(bankOptions.map((o) => o.id), containsAll(['oranlar', 'kredi_notu', 'pos']));
    final bankOut = SocialCommands.sendChatMessage(base: game, content: content, npcId: bankDef.id, optionId: 'oranlar');
    expect(bankOut.state.social.messages.last.text, contains('NetPara'));

    final supplierDef = content.npc('npc_supplier_anadolu');
    final supplierOptions = DialogueEngine.optionsFor(state: game, content: content, def: supplierDef);
    expect(supplierOptions.map((o) => o.id), containsAll(['firsat', 'teslimat']));
    final supplierOut = SocialCommands.sendChatMessage(base: game, content: content, npcId: supplierDef.id, optionId: 'teslimat');
    expect(supplierOut.state.social.messages.last.text, contains('Teslimat'));
  });

  test('vakit geçirme bir zaman bloğu harcar; blok bitince reddedilir', () {
    var game = newTestGame(content);
    for (var i = 0; i < 4; i++) {
      final out = SocialCommands.spendTimeWithNpc(base: game, content: content, npcId: 'npc_arkadas');
      game = out.state;
    }
    expect(game.social.player.timeSlotsLeft, 0);
    expect(game.social.player.energy, 60);
    expect(game.social.npcs['npc_arkadas']!.relationship, 62 + 4 * 5);
    expect(
      () => SocialCommands.spendTimeWithNpc(base: game, content: content, npcId: 'npc_arkadas'),
      throwsA(isA<GameException>()),
    );
    expect(
      () => SocialCommands.restAtHome(base: game, content: content),
      throwsA(isA<GameException>()),
    );
    // Aile/sosyal dışındaki kişilerle vakit geçirme şimdilik kapalı.
    expect(
      () => SocialCommands.spendTimeWithNpc(base: newTestGame(content), content: content, npcId: 'npc_banka_tarim'),
      throwsA(isA<GameException>()),
    );
  });

  test('evde dinlenmek enerjiyi yükseltir ve zaman bloğu harcar', () {
    final start = newTestGame(content);
    final out = SocialCommands.restAtHome(base: start, content: content);
    expect(out.state.social.player.timeSlotsLeft, 3);
    expect(out.state.social.player.energy, 96);
    expect(out.state.social.player.morale, 73);
    expect(out.message, isNotEmpty);
  });

  test('gün sonu zaman bloklarını yeniler ve ihmal edilen ilişkileri zayıflatır', () {
    final game = newTestGame(content).deepCopy();
    final anne = game.social.npcs['npc_anne']!;
    anne.relationship = 80;
    anne.trust = 80;
    anne.lastInteractionDay = 1;
    game.social.player.timeSlotsLeft = 0;
    game.social.player.energy = 40;
    game.social.player.socialNeed = 50;

    // 2. gün: fark 1, aşınma yok.
    SocialEngine.run(state: game, content: content, targetDay: 2);
    expect(anne.relationship, 80);
    expect(game.social.player.timeSlotsLeft, 4);
    expect(game.social.player.energy, 58);
    expect(game.social.player.socialNeed, 48);

    // 3. gün: fark 2 (< 3), aşınma yok.
    SocialEngine.run(state: game, content: content, targetDay: 3);
    expect(anne.relationship, 80);

    // 4. gün: fark 3, ilişki 1 azalır.
    SocialEngine.run(state: game, content: content, targetDay: 4);
    expect(anne.relationship, 79);
    expect(anne.trust, 80);

    // 5. gün: fark 4 (çift), ilişki ve güven 1 azalır.
    SocialEngine.run(state: game, content: content, targetDay: 5);
    expect(anne.relationship, 78);
    expect(anne.trust, 79);
    expect(SocialOps.categoryLabel('aile'), 'Aile');
  });

  test('konum paylaş seçeneği harita hedefli konum mesajı üretir', () {
    final start = newTestGame(content);
    final def = content.npc('npc_anne');
    final out = SocialCommands.sendChatMessage(base: start, content: content, npcId: def.id, optionId: 'konum').state;
    final loc = out.social.messages.last;
    expect(loc.fromPlayer, isFalse);
    expect(loc.actionKind, 'location');
    expect(loc.actionData, isNotNull);
    expect(loc.actionData!['label'], isA<String>());
    expect((loc.actionData!['lat'] as num).toDouble(), inInclusiveRange(40.94, 41.02));
    expect((loc.actionData!['lon'] as num).toDouble(), inInclusiveRange(29.0, 29.12));
  });
}
