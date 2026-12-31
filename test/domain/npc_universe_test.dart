import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/core/game_exception.dart';
import 'package:is_simulasyonu/domain/commands/social_commands.dart';
import 'package:is_simulasyonu/domain/engine/new_game_factory.dart';
import 'package:is_simulasyonu/domain/social/social_ops.dart';

import '../test_helpers.dart';

void main() {
  final content = loadTestContent();

  test('Excel NPC evreni 5000 kişi üretir; id, telefon, isim ve hikâyeler benzersiz', () {
    expect(content.universeNpcs.length, 5000);
    final ids = content.universeNpcs.map((n) => n.id).toSet();
    final phones = content.universeNpcs.map((n) => n.phone).toSet();
    final names = content.universeNpcs.map((n) => n.name).toSet();
    final stories = content.universeNpcs.map((n) => n.bio).toSet();
    expect(ids.length, 5000);
    expect(phones.length, 5000);
    expect(names.length, 5000);
    expect(stories.length, 5000);
    expect(content.universeNpcs.first.id, 'npc_u0001');
    expect(content.universeNpcs.last.id, 'npc_u5000');
    expect(
      content.universeNpcs.every((n) => RegExp(r'^05\d{2} \d{3} \d{2} \d{2}$').hasMatch(n.phone)),
      isTrue,
      reason: 'Her NPC’nin tekil ve geçerli biçimde telefon numarası olmalı',
    );
    expect(
      content.universeNpcs.every((n) => n.firstName.isNotEmpty && n.lastName.isNotEmpty && n.role.isNotEmpty && n.bio.length >= 30),
      isTrue,
    );
    expect(content.universeNpcs.map((n) => n.occupationGroup).toSet().length, greaterThanOrEqualTo(10));
    expect(content.universeNpcs.any((n) => n.brand.isNotEmpty), isTrue);
    expect(content.universeById['npc_u2500']?.occupationGroup, isNotEmpty);
  });

  test('başta hiçbir evren NPC’siyle tanışık değiliz; tanışınca mesaj atılabilir', () {
    final state = NewGameFactory.create(content: content, seed: 42, individualStart: true);
    expect(state.social.npcs.keys.where((id) => content.universeById.containsKey(id)), isEmpty);

    final stranger = SocialOps.strangers(content, state, count: 5).first;
    expect(content.universeById.containsKey(stranger.id), isTrue);
    expect(SocialOps.isMet(state, content, stranger.id), isFalse);
    expect(SocialOps.visibleNpcs(content, state).any((n) => n.id == stranger.id), isFalse);
    expect(
      () => SocialCommands.sendChatMessage(base: state, content: content, npcId: stranger.id, optionId: 'hal'),
      throwsA(isA<GameException>()),
    );

    final met = SocialCommands.meetNpc(base: state, content: content, npcId: stranger.id).state;
    expect(met.social.npcs.containsKey(stranger.id), isTrue);
    expect(SocialOps.isMet(met, content, stranger.id), isTrue);
    expect(SocialOps.visibleNpcs(content, met).any((n) => n.id == stranger.id), isTrue);
    expect(
      () => SocialCommands.meetNpc(base: met, content: content, npcId: stranger.id),
      throwsA(isA<GameException>()),
    );

    final chatted = SocialCommands.sendChatMessage(base: met, content: content, npcId: stranger.id, optionId: 'hal').state;
    expect(chatted.social.messages.any((m) => m.npcId == stranger.id), isTrue);
    expect(chatted.social.npcs[stranger.id]!.relationship, greaterThan(met.social.npcs[stranger.id]!.relationship - 1));
  });
}
