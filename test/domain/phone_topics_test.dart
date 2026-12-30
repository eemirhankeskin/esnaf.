import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/core/game_exception.dart';
import 'package:is_simulasyonu/domain/commands/social_commands.dart';
import 'package:is_simulasyonu/domain/content/content_models.dart';
import 'package:is_simulasyonu/domain/entities/finance.dart';
import 'package:is_simulasyonu/domain/finance/ledger.dart';
import 'package:is_simulasyonu/domain/social/phone_topics.dart';

import '../test_helpers.dart';

void main() {
  late GameContent content;
  setUpAll(() => content = loadTestContent());

  test('telefon konu kısayolları NPC türüne ve soruna göre gelir', () {
    final game = newTestGame(content).deepCopy();
    final friendTopics = callTopicsFor(state: game, content: content, def: content.npc('npc_anne'));
    expect(friendTopics.map((t) => t.id), contains('hal_hatir'));

    final lonely = game.deepCopy();
    final anne = lonely.social.npcs['npc_anne']!;
    anne.relationship = 45;
    anne.lastInteractionDay = 1;
    lonely.day = 4; // 5. gün: uzun aradan sonra gönül alma konusu açılır
    expect(callTopicsFor(state: lonely, content: content, def: content.npc('npc_anne')).map((t) => t.id), contains('gonul_al'));

    final poorEmployee = game.deepCopy();
    poorEmployee.employees.first.salaryKurus = 1200000;
    expect(callTopicsFor(state: poorEmployee, content: content, def: content.npc('npc_ayse')).map((t) => t.id), contains('maas_konus'));
    expect(callTopicsFor(state: game, content: content, def: content.npc('npc_supplier_anadolu')).map((t) => t.id), contains('siparis_konus'));
    expect(callTopicsFor(state: game, content: content, def: content.npc('npc_banka_tarim')).map((t) => t.id), containsAll(['kredi_konus', 'mevduat_konus']));
    expect(callTopicsFor(state: game, content: content, def: content.npc('npc_musteri_mehmet')).map((t) => t.id), contains('sikayet_coz'));
  });

  test('telefonla konuşmak zaman bloğu harcar, arama kaydeder ve sorunu çözer', () {
    final game = newTestGame(content).deepCopy();
    game.employees.first.salaryKurus = 1200000;
    final beforeSat = game.employees.first.satisfaction;
    final out = SocialCommands.callWithTopic(
      base: game,
      content: content,
      npcId: 'npc_ayse',
      topicId: 'maas_konus',
      durationSeconds: 42,
    );
    final s = out.state;
    final npc = s.social.npcs['npc_ayse']!;
    expect(s.social.player.timeSlotsLeft, 3);
    expect(s.employees.first.satisfaction, greaterThan(beforeSat));
    expect(npc.trust, greaterThan(content.npc('npc_ayse').defaultTrust));
    expect(npc.relationship, greaterThan(content.npc('npc_ayse').defaultRelationship));
    expect(s.phone.calls, hasLength(1));
    expect(s.phone.calls.single.npcId, 'npc_ayse');
    expect(s.phone.calls.single.durationSeconds, 42);
    expect(npc.memories.any((m) => m.text.contains('Maaş')), isTrue);
    expect(out.message, isNotEmpty);
    expect(() => LedgerMath.assertBalanced(s), returnsNormally);

    // Aynı gün aynı konu tekrar konuşulmaz.
    expect(
      () => SocialCommands.callWithTopic(base: s, content: content, npcId: 'npc_ayse', topicId: 'maas_konus', durationSeconds: 5),
      throwsA(isA<GameException>()),
    );
  });

  test('müşteri şikâyeti telefonda çözülünce itibar ve segment memnuniyeti artar', () {
    final game = newTestGame(content).deepCopy();
    final repBefore = game.company.reputation;
    final satBefore = game.customers.segments.values.first.satisfaction;
    final out = SocialCommands.callWithTopic(
      base: game,
      content: content,
      npcId: 'npc_musteri_mehmet',
      topicId: 'sikayet_coz',
      durationSeconds: 30,
    );
    expect(out.state.company.reputation, repBefore + 1);
    expect(out.state.customers.segments.values.first.satisfaction, satBefore + 2);
    expect(out.state.social.npcs['npc_musteri_mehmet']!.relationship, content.npc('npc_musteri_mehmet').defaultRelationship + 4);
  });

  test('kira borcu olan mülk sahibiyle telefon görüşmesi ihlal gününü azaltır', () {
    final game = newTestGame(content).deepCopy();
    game.contracts.activeLease!.breachDays = 3;
    game.finance.accounts[Accounts.rentPayable] = -1000000;
    game.finance.accounts[Accounts.rent] = 1000000;
    expect(
      callTopicsFor(state: game, content: content, def: content.npc('npc_emlak_hasan')).map((t) => t.id),
      contains('kira_konus'),
    );
    final out = SocialCommands.callWithTopic(
      base: game,
      content: content,
      npcId: 'npc_emlak_hasan',
      topicId: 'kira_konus',
      durationSeconds: 20,
    );
    expect(out.state.contracts.activeLease!.breachDays, 1);
  });
}
