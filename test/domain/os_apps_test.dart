import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/core/game_exception.dart';
import 'package:is_simulasyonu/domain/commands/business_commands.dart';
import 'package:is_simulasyonu/domain/commands/os_commands.dart';
import 'package:is_simulasyonu/domain/content/content_models.dart';
import 'package:is_simulasyonu/domain/engine/new_game_factory.dart';
import 'package:is_simulasyonu/domain/entities/finance.dart';
import 'package:is_simulasyonu/domain/entities/os_layout.dart';
import 'package:is_simulasyonu/domain/finance/ledger.dart';

import '../test_helpers.dart';

void main() {
  late GameContent content;
  setUpAll(() => content = loadTestContent());

  test('yeni oyun yalnızca sistem uygulamaları ve iki widget ile başlar', () {
    final state = NewGameFactory.create(content: content, seed: 7, individualStart: true);
    final layout = state.phone.layout;
    for (final id in OsLayoutState.systemApps) {
      expect(layout.isInstalled(id), isTrue, reason: id);
    }
    expect(layout.isInstalled('network'), isFalse);
    expect(layout.isInstalled('whatsapp'), isFalse);
    expect(layout.isInstalled('bank_tarim'), isFalse);
    expect(layout.hasWidget('day'), isTrue);
    expect(layout.hasWidget('weather'), isTrue);
    expect(layout.itemFor('widget:day')!.page, 0);
    expect(layout.itemFor('widget:day')!.col, 0);
    expect(layout.itemFor('widget:day')!.row, 0);
    expect(state.businessStarted, isFalse);
  });

  test('AppMarket kurulum/kaldırma ve widget işlemleri çalışır', () {
    var state = NewGameFactory.create(content: content, seed: 7, individualStart: true);
    final installed = OsCommands.installApp(base: state, content: content, appId: 'network').state;
    expect(installed.phone.layout.isInstalled('network'), isTrue);
    expect(installed.phone.layout.itemFor('app:network'), isNotNull);
    expect(
      () => OsCommands.installApp(base: installed, content: content, appId: 'network'),
      throwsA(isA<GameException>()),
    );
    expect(
      () => OsCommands.uninstallApp(base: installed, content: content, appId: 'phone'),
      throwsA(isA<GameException>()),
    );
    final removed = OsCommands.uninstallApp(base: installed, content: content, appId: 'network').state;
    expect(removed.phone.layout.isInstalled('network'), isFalse);
    expect(removed.phone.layout.itemFor('app:network'), isNull);

    final noWeather = OsCommands.removeWidget(base: removed, content: content, widgetId: 'weather').state;
    expect(noWeather.phone.layout.hasWidget('weather'), isFalse);
    expect(noWeather.phone.layout.itemFor('widget:weather'), isNull);
    expect(
      () => OsCommands.removeWidget(base: noWeather, content: content, widgetId: 'day'),
      throwsA(isA<GameException>()),
    );
    final withWeather = OsCommands.installWidget(base: noWeather, content: content, widgetId: 'weather').state;
    expect(withWeather.phone.layout.hasWidget('weather'), isTrue);
    expect(withWeather.phone.layout.itemFor('widget:weather'), isNotNull);
  });

  test('ana ekranda öğe taşıma/yer değiştirme ve gün widget’ı sabitliği', () {
    var state = NewGameFactory.create(content: content, seed: 7, individualStart: true);
    state = OsCommands.installApp(base: state, content: content, appId: 'network').state;
    final a = state.phone.layout.itemFor('app:appmarket')!;
    final b = state.phone.layout.itemFor('app:kamera')!;
    final aPos = (a.page, a.col, a.row);
    final bPos = (b.page, b.col, b.row);
    final swapped = OsCommands.moveHomeItem(
      base: state,
      content: content,
      key: 'app:appmarket',
      page: bPos.$1,
      col: bPos.$2,
      row: bPos.$3,
    ).state;
    expect(swapped.phone.layout.itemFor('app:appmarket')!.col, bPos.$2);
    expect(swapped.phone.layout.itemFor('app:kamera')!.col, aPos.$2);
    expect(swapped.phone.layout.itemFor('app:kamera')!.row, aPos.$3);
    // Gün widget'ı taşınabilir ama kaldırılamaz.
    final dayMoved = OsCommands.moveHomeItem(base: swapped, content: content, key: 'widget:day', page: 1, col: 2, row: 0).state;
    expect(dayMoved.phone.layout.itemFor('widget:day')!.page, 1);
    expect(dayMoved.phone.layout.itemFor('widget:day')!.col, 2);
    expect(
      () => OsCommands.removeWidget(base: dayMoved, content: content, widgetId: 'day'),
      throwsA(isA<GameException>()),
    );
  });

  test('şirket kurulunca işletme motorları devreye girer', () {
    final fresh = NewGameFactory.create(content: content, seed: 7, individualStart: true);
    final before = runDays(content, fresh, 3).state;
    expect(before.finance.balance(Accounts.rentPayable), 0, reason: 'Şirket kurulmadan kira tahakkuk etmez');
    final started = BusinessCommands.startBusiness(base: before, content: content, companyName: 'Yıldız Market').state;
    expect(started.businessStarted, isTrue);
    expect(started.company.name, 'Yıldız Market');
    final after = runDays(content, started, 1).state;
    expect(after.finance.balance(Accounts.rentPayable), lessThan(0));
    expect(() => LedgerMath.assertBalanced(after), returnsNormally);
  });
}
