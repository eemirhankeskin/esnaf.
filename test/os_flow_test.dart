import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/app/app.dart';
import 'package:is_simulasyonu/application/session/providers.dart';
import 'package:is_simulasyonu/core/money.dart';
import 'package:is_simulasyonu/domain/commands/bank_commands.dart';
import 'package:is_simulasyonu/domain/commands/banking_commands.dart';
import 'package:is_simulasyonu/domain/commands/contract_commands.dart';
import 'package:is_simulasyonu/domain/commands/vehicle_commands.dart';
import 'package:is_simulasyonu/domain/engine/new_game_factory.dart';
import 'package:is_simulasyonu/domain/entities/finance.dart';
import 'package:is_simulasyonu/domain/realestate/property_market.dart';
import 'package:is_simulasyonu/features/chat/chat_thread_screen.dart';
import 'package:is_simulasyonu/features/os/notification_delivery.dart';

import 'support/fakes.dart';
import 'test_helpers.dart';

void main() {
  Future<void> pumpApp(WidgetTester tester, MemoryGameRepository repo) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          gameRepositoryProvider.overrideWithValue(repo),
          contentRepositoryProvider.overrideWithValue(FakeContentRepository()),
        ],
        child: const IsletmeApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> newGame(WidgetTester tester) async {
    await tester.tap(find.text('Yeni Oyun').first);
    await tester.pumpAndSettle();
    await completeStartProfile(tester);
  }

  /// Zaman widget'ının hız düğmesiyle 3600×'e çıkıp 00:00'ı aşarak günü
  /// otomatik kapatır; günlük rapor alt kartı açılır.
  Future<void> advanceOneDay(WidgetTester tester) async {
    final speed = find.byKey(const Key('time_speed_button'));
    if (speed.evaluate().isEmpty) {
      final dot0 = find.byKey(const Key('home_page_dot_0'));
      if (dot0.evaluate().isNotEmpty) {
        await tester.tap(dot0);
        await tester.pumpAndSettle();
      }
    }
    final container = ProviderScope.containerOf(tester.element(find.byType(IsletmeApp)));
    final startDay = container.read(gameSessionProvider).valueOrNull?.state.day ?? 0;
    container.read(timeSpeedProvider.notifier).state = 3600;
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      final day = container.read(gameSessionProvider).valueOrNull?.state.day ?? 0;
      if (day > startDay) break;
    }
    await tester.pumpAndSettle();
  }

  testWidgets('Haritadaki OSM binası seçilir ve satın alınır', (tester) async {
    final content = loadTestContent();
    final initial = fundedTestGame(content, seed: 42);
    final repo = MemoryGameRepository(legacyHome: false);
    await repo.createSlot(slotId: 1, name: 'Harita', initialState: initial);
    await pumpApp(tester, repo);
    await tester.tap(find.text('Devam Et').first);
    await tester.pumpAndSettle();
    final harita = find.byKey(const Key('app_icon_harita'));
    if (harita.evaluate().isEmpty) {
      await tester.drag(find.byType(PageView).first, const Offset(-320, 0));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const Key('app_icon_harita')));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2000)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const Key('map_reset')));
    await tester.pumpAndSettle();

    // Harita verisinden örnek binanın ekran konumunu hesapla (Kılıç Apartmanı).
    final rawBytes = File('assets/map/kadikoy_map.json.gz').readAsBytesSync();
    final map = jsonDecode(utf8.decode(gzip.decode(rawBytes))) as Map<String, dynamic>;
    final bounds = (map['bounds'] as List).cast<num>();
    final minLon = bounds[0].toDouble();
    final minLat = bounds[1].toDouble();
    final maxLon = bounds[2].toDouble();
    final maxLat = bounds[3].toDouble();
    final rect = tester.getRect(find.byKey(const Key('harita_map')));
    final cosLat = math.cos((minLat + maxLat) / 2 * math.pi / 180);
    final xSpan = (maxLon - minLon) * cosLat;
    final ySpan = maxLat - minLat;
    final scale = math.min(rect.width / xSpan, rect.height / ySpan);
    final ox = (rect.width - xSpan * scale) / 2;
    final oy = (rect.height - ySpan * scale) / 2;
    const targetLon = 29.09101;
    const targetLat = 40.960058;
    final tapPoint = rect.topLeft +
        Offset(ox + (targetLon - minLon) * cosLat * scale, oy + (maxLat - targetLat) * scale);
    await tester.tapAt(tapPoint);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('map_osm_building_sheet')), findsOneWidget);
    expect(find.textContaining('Kılıç Apartmanı'), findsOneWidget);
    final cashBefore = repo.slots[1]!.state.finance.accounts[Accounts.cash]!;
    await tester.tap(find.byKey(const Key('osm_buy_button')));
    await tester.pumpAndSettle();
    final state = repo.slots[1]!.state;
    expect(state.worldMap.owns('osm_456748380'), isTrue);
    expect(state.finance.accounts[Accounts.cash], lessThan(cashBefore));
    await tester.tapAt(tapPoint);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('map_osm_building_sheet')), findsOneWidget);
    expect(find.text('Bu bina senin'), findsOneWidget);
    expect(find.byKey(const Key('osm_buy_button')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('banka uygulamasında IBAN’a para gönderilir, bildirim merkezinde görünür', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await newGame(tester);

    // Tarım Bankası uygulamasını aç ve kuruluş kredisiyle hesap oluştur.
    await tester.tap(find.byKey(const Key('app_icon_bank_tarim')));
    await tester.pumpAndSettle();
    expect(find.text('Net varlık'), findsOneWidget);
    expect(find.text('Yaklaşan ödemeler'), findsOneWidget);
    await tester.tap(find.text('Kredi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kredi Al'));
    await tester.pumpAndSettle();
    expect(find.text('Kuruluş Kredisi'), findsOneWidget);
    await tester.ensureVisible(find.text('Krediyi Kullan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Krediyi Kullan'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.banking.demandOf('bank_tarim'), 10000000);

    // Banka/POS sekmesinde IBAN ile kayıtlı alıcıya (Nermin Hanım) para gönder.
    await tester.tap(find.text('Banka/POS'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('bank_iban_bank_tarim')), findsOneWidget);
    await tester.tap(find.byKey(const Key('bank_send_button_bank_tarim')));
    await tester.pumpAndSettle();
    expect(find.text('IBAN ile Para Gönder'), findsOneWidget);
    await tester.tap(find.byKey(const Key('iban_recipient_npc_anne')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('iban_amount_field')), '5000');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('iban_send_submit')));
    await tester.pumpAndSettle();

    final s = repo.slots[1]!.state;
    expect(s.banking.demandOf('bank_tarim'), 9500000);
    expect(s.finance.accounts['equity.drawings'], 500000);
    expect(s.phone.notifications, hasLength(1));
    expect(s.phone.notifications.first.appId, 'bank_tarim');
    expect(s.phone.notifications.first.body, contains('Nermin Hanım'));
    expect(find.textContaining('gönderildi'), findsWidgets);
    // Uygulama içindeyken üstten canlı bildirim balonu düşer.
    expect(find.byKey(const Key('os_banner')), findsOneWidget);

    // Bildirim balonu kendi süresi dolunca kapanır.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('os_banner')), findsNothing);
    await tester.tap(find.byKey(const Key('phone_home_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('time_widget')), findsOneWidget);
    await tester.fling(find.byKey(const Key('notification_center_handle')), const Offset(0, 180), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Bildirimler'), findsOneWidget);
    expect(find.textContaining('Nermin Hanım adlı kişiye gönderildi'), findsOneWidget);

    // Bildirime dokununca ilgili banka uygulaması açılır ve bildirim okundu olur.
    await tester.tap(find.byKey(const Key('notification_item_0')));
    await tester.pumpAndSettle();
    expect(find.text('Yaklaşan ödemeler'), findsOneWidget);
    expect(repo.slots[1]!.state.phone.notifications.first.read, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('yeni gün bildirimleri hemen değil, 2 dakika içinde karışık sırayla balon olarak gelir', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await newGame(tester);
    final before = repo.slots[1]!.state.deepCopy();

    await advanceOneDay(tester);
    expect(repo.slots[1]!.state.day, 1);
    expect(find.byKey(const Key('time_widget')), findsOneWidget);
    expect(find.byKey(const Key('os_banner')), findsNothing, reason: 'Gün ilerleyince bildirimler hemen düşmez');

    final after = repo.slots[1]!.state;
    final expected = collectNewDayNotices(before: before, after: after, content: loadTestContent());
    expect(expected, isNotEmpty);
    final seen = <String>{};
    for (var second = 0; second < 120; second++) {
      await tester.pump(const Duration(seconds: 1));
      final banner = find.byKey(const Key('os_banner'));
      if (banner.evaluate().isEmpty) continue;
      for (final n in expected) {
        final key = '${n.appId}:${n.title}:${n.body}';
        if (seen.contains(key)) continue;
        final hasTitle = find.descendant(of: banner, matching: find.text(n.title)).evaluate().isNotEmpty;
        final hasBody = find.descendant(of: banner, matching: find.text(n.body)).evaluate().isNotEmpty;
        if (hasTitle && hasBody) seen.add(key);
      }
    }
    expect(seen, containsAll(expected.map((n) => '${n.appId}:${n.title}:${n.body}')));
    // Son balonun kendiliğinden kapanmasını bekle.
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('os_banner')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('3. günde cevapsız arama bildirimi de 2 dakika içinde balon olarak düşer', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await newGame(tester);

    for (var i = 0; i < 3; i++) {
      await advanceOneDay(tester);
      final reject = find.byKey(const Key('incoming_call_reject'));
      if (reject.evaluate().isNotEmpty) {
        expect(find.byKey(const Key('incoming_call_accept')), findsOneWidget);
        await tester.tap(reject);
        await tester.pumpAndSettle();
      }
    }
    expect(repo.slots[1]!.state.day, 3);
    expect(find.byKey(const Key('os_banner')), findsNothing);
    final notification = repo.slots[1]!.state.phone.notifications.firstWhere((n) => n.body == 'Cevapsız arama · seni aradı.');
    expect(notification.appId, 'phone');

    var seen = false;
    for (var second = 0; second < 120 && !seen; second++) {
      await tester.pump(const Duration(seconds: 1));
      seen = find.text('Cevapsız arama · seni aradı.').evaluate().isNotEmpty;
    }
    expect(seen, isTrue, reason: 'Cevapsız arama balonu 2 dakika içinde gelmeli');
    expect(find.byKey(const Key('os_banner')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Zaman widget’ı 4 uygulamalık kare olarak 1. sayfada kalır; 2. sayfada hava durumu widget’ı vardır', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await newGame(tester);

    final advance = find.byKey(const Key('time_widget'));
    expect(advance, findsOneWidget);
    expect(find.byKey(const Key('weather_widget')), findsNothing);
    final advanceSize = tester.getSize(advance);
    expect(advanceSize.width, greaterThan(160));
    expect(advanceSize.height, greaterThan(170));
    expect(advanceSize.width, lessThan(advanceSize.height + 1), reason: 'Kare (2x2) widget');

    await tester.drag(find.byType(PageView), const Offset(-280, 0));
    await tester.pumpAndSettle();
    expect(advance, findsNothing, reason: 'Zaman widget’ı sayfayla birlikte kayar, sabit kalmaz');
    final weather = find.byKey(const Key('weather_widget'));
    expect(weather, findsOneWidget);
    expect(find.text('Hava Durumu'), findsOneWidget);
    expect(find.text('Soğuk ve yağışlı'), findsOneWidget);
    final weatherSize = tester.getSize(weather);
    expect(weatherSize.width, greaterThan(160));
    expect(weatherSize.height, greaterThan(170));

    await tester.drag(find.byType(PageView), const Offset(280, 0));
    await tester.pumpAndSettle();
    expect(advance, findsOneWidget);
    expect(weather, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Ayarlar’dan duvar kâğıdı değişir; Notlar uygulamasında not eklenir ve sabitlenir', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await newGame(tester);

    // Duvar kâğıdı seçimi
    await tester.tap(find.byKey(const Key('dock_app_settings')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('wallpaper_gok')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('wallpaper_gok')));
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.phone.wallpaperId, 'gok');
    await tester.tap(find.byKey(const Key('phone_home_button')));
    await tester.pumpAndSettle();

    // Notlar uygulaması
    await tester.ensureVisible(find.byKey(const Key('app_icon_notlar')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('app_icon_notlar')));
    await tester.pumpAndSettle();
    expect(find.text('Henüz not yok'), findsOneWidget);
    await tester.tap(find.byKey(const Key('new_note_button')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('note_title_field')), 'Alışveriş listesi');
    await tester.enterText(find.byKey(const Key('note_body_field')), 'Süt ve ekmek alınacak');
    await tester.tap(find.byKey(const Key('note_save_button')));
    await tester.pumpAndSettle();

    final notes = repo.slots[1]!.state.phone.notes;
    expect(notes, hasLength(1));
    expect(notes.first.title, 'Alışveriş listesi');
    expect(find.text('Alışveriş listesi'), findsOneWidget);

    await tester.tap(find.byKey(Key('pin_note_${notes.first.id}')));
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.phone.notes.first.pinned, isTrue);

    // Notu düzenle
    await tester.tap(find.byKey(Key('note_item_${notes.first.id}')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('note_body_field')), 'Süt, ekmek ve yumurta');
    await tester.tap(find.byKey(const Key('note_save_button')));
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.phone.notes.first.body, 'Süt, ekmek ve yumurta');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Telefon uygulamasında güven/ilişki barları ve canlı sayaçlı sesli arama', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await newGame(tester);

    await tester.tap(find.byKey(const Key('dock_app_phone')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('phone_tab_calls')), findsOneWidget);
    expect(find.byKey(const Key('phone_tab_contacts')), findsOneWidget);
    expect(
      tester.getCenter(find.byKey(const Key('phone_tab_calls'))).dx,
      lessThan(tester.getCenter(find.byKey(const Key('phone_tab_contacts'))).dx),
    );
    expect(find.byKey(const Key('phone_calls_empty')), findsOneWidget);
    await tester.tap(find.byKey(const Key('phone_tab_contacts')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('contact_npc_anne')));
    await tester.pumpAndSettle();
    expect(find.text('Güven'), findsOneWidget);
    expect(find.text('İlişki'), findsOneWidget);

    await tester.tap(find.byKey(const Key('call_button_npc_anne')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('call_end_button')), findsOneWidget);
    expect(find.text('Aranıyor…'), findsOneWidget);

    // Sayaç gerçek zamanlı ilerler; kapatınca 1 zaman bloğu harcanır ve süre kaydedilir.
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('00:03'), findsOneWidget);
    await tester.tap(find.byKey(const Key('call_end_button')));
    await tester.pumpAndSettle();

    final state = repo.slots[1]!.state;
    expect(state.social.player.timeSlotsLeft, 3);
    expect(state.social.npcs['npc_anne']!.relationship, 85);
    expect(state.phone.calls, hasLength(1));
    expect(state.phone.calls.first.npcId, 'npc_anne');
    expect(state.phone.calls.first.durationSeconds, 3);
    await tester.tap(find.byKey(const Key('phone_tab_calls')));
    await tester.pumpAndSettle();
    expect(find.text('Son Aramalar · 1'), findsOneWidget);
    expect(find.text('3 sn'), findsWidgets);

    // Arama süresi her görüşmede değişkenlik gösterebilir (sayaç gerçek zamanlı).
    await tester.tap(find.byKey(const Key('phone_tab_contacts')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('contact_npc_anne')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('call_button_npc_anne')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Aranıyor…'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.text('Görüşme sürüyor'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('00:05'), findsOneWidget);
    await tester.tap(find.byKey(const Key('call_end_button')));
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.phone.calls, hasLength(2));
    expect(repo.slots[1]!.state.phone.calls.last.durationSeconds, 5);
    expect(tester.takeException(), isNull);
  });

  testWidgets('WhattApp sohbetlerinde genişletilmiş gerçekçi seçenekler ve mesaj saatleri çalışır', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await newGame(tester);

    await tester.tap(find.byKey(const Key('app_icon_whatsapp')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aile').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nermin Hanım'));
    await tester.pumpAndSettle();
    expect(find.textContaining('çevrimiçi'), findsOneWidget);
    expect(find.byKey(const Key('chat_option_saglik')), findsOneWidget);
    expect(find.byKey(const Key('chat_option_destek')), findsOneWidget);
    await tester.tap(find.byKey(const Key('chat_option_saglik')));
    await tester.pumpAndSettle();
    final messages = repo.slots[1]!.state.social.messages;
    expect(messages.length, 2);
    expect(messages.last.text, contains('Sağ ol'));
    expect(RegExp(r'^\d{2}:\d{2}$').hasMatch(messageTimeLabel(messages.last)), isTrue);
    expect(repo.slots[1]!.state.social.npcs['npc_anne']!.relationship, 82);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Safari açılınca booge.com arama motoru gelir; arama sonuçları yerel sayfalara gider', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await newGame(tester);

    await tester.tap(find.byKey(const Key('dock_app_safari')));
    await tester.pumpAndSettle();
    final address = find.byKey(const Key('safari_address'));
    expect(tester.widget<Text>(address).data, 'booge.com');
    expect(find.byKey(const Key('booge_logo_home')), findsOneWidget);
    expect(find.textContaining('esnaf.web'), findsNothing);

    await tester.enterText(find.byKey(const Key('booge_search_field')), 'enflasyon');
    await tester.tap(find.byKey(const Key('booge_search_button')));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(address).data, contains('booge.com/ara?q=enflasyon'));
    expect(find.byKey(const Key('booge_result_piyasa')), findsWidgets);
    await tester.tap(find.byKey(const Key('booge_result_piyasa')).first);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(address).data, 'booge.com/piyasa');
    expect(find.text('Politika faizi'), findsOneWidget);

    await tester.tap(find.byKey(const Key('safari_back_page')));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(address).data, 'booge.com');
    await tester.tap(find.byKey(const Key('safari_tile_rakipler')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Bizim fiyat endeksimiz'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Sahibi.com İlan ver: kiracı uyarı görür ve ilan yayınlayamaz', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await newGame(tester);

    await tester.tap(find.byKey(const Key('app_icon_classifieds')));
    await tester.pumpAndSettle();
    // Mesajlar sekmesi kaldırıldı; mesajlaşma yalnızca WhattApp'ta.
    expect(find.byKey(const Key('sahibinden_tab_2')), findsOneWidget);
    expect(find.byKey(const Key('sahibinden_tab_3')), findsNothing);
    await tester.tap(find.byKey(const Key('sahibinden_tab_2')));
    await tester.pumpAndSettle();
    expect(find.text('İlan Ver'), findsOneWidget);
    expect(find.byKey(const Key('own_listing_need_owner')), findsOneWidget);
    expect(find.text('Yayındaki İlanlarım · 0'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('own_listing_price_field')), '25000');
    await tester.tap(find.byKey(const Key('own_listing_publish')));
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.contracts.activeOwnListings, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Sahibi.com İlan ver: dükkân sahibi ilan yayınlar ve kaldırır', (tester) async {
    final content = loadTestContent();
    final ownerRepo = MemoryGameRepository();
    await ownerRepo.createSlot(slotId: 1, name: 'Malik', initialState: ownedStoreGame(content));
    await pumpApp(tester, ownerRepo);

    await tester.tap(find.text('Devam Et').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('app_icon_classifieds')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sahibinden_tab_2')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('own_listing_need_owner')), findsNothing);

    await tester.enterText(find.byKey(const Key('own_listing_price_field')), '25000');
    await tester.tap(find.byKey(const Key('own_listing_publish')));
    await tester.pumpAndSettle();
    final listings = ownerRepo.slots[1]!.state.contracts.activeOwnListings;
    expect(listings, hasLength(1));
    expect(listings.first.kind, 'kira');
    expect(listings.first.priceKurus, 2500000);
    expect(find.text('Yayındaki İlanlarım · 1'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    final removeButton = find.byKey(Key('own_listing_remove_${listings.first.id}'));
    await tester.ensureVisible(removeButton);
    await tester.pumpAndSettle();
    await tester.tap(removeButton);
    await tester.pumpAndSettle();
    expect(ownerRepo.slots[1]!.state.contracts.activeOwnListings, isEmpty);
    expect(find.text('Yayındaki İlanlarım · 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Sahibi.com ilanına gelen teklif görünür; pazarlık reddi sonrası kabul edilir', (tester) async {
    final content = loadTestContent();
    var state = ownedStoreGame(content);
    final property = content.propertiesById[state.store.propertyId]!;
    state = ContractCommands.createOwnListing(
      base: state,
      content: content,
      kind: 'kira',
      priceKurus: PropertyMarket.currentRent(state, property),
    ).state;
    for (var i = 0; i < 3 && state.contracts.ownListings.first.offers.isEmpty; i++) {
      state = runDays(content, state, 1).state;
    }
    final listing = state.contracts.ownListings.first;
    final offer = listing.offers.first;

    final repo = MemoryGameRepository();
    await repo.createSlot(slotId: 1, name: 'İlan', initialState: state);
    await pumpApp(tester, repo);
    await tester.tap(find.text('Devam Et').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('app_icon_classifieds')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sahibinden_tab_2')));
    await tester.pumpAndSettle();

    expect(find.byKey(Key('listing_offer_${offer.id}')), findsOneWidget);
    expect(find.text(offer.npcName), findsOneWidget);
    expect(find.text('Bekliyor'), findsOneWidget);

    // Çok yüksek karşı teklif reddedilir, ilan ve teklif korunur.
    final counterButton = find.byKey(Key('offer_counter_${offer.id}'));
    await tester.ensureVisible(counterButton);
    await tester.pumpAndSettle();
    await tester.tap(counterButton);
    await tester.pumpAndSettle();
    final tooHigh = offer.amountKurus + (listing.priceKurus - offer.amountKurus) * 3 ~/ 4;
    await tester.enterText(find.byKey(const Key('counter_amount_field')), editableTl(tooHigh));
    await tester.tap(find.byKey(const Key('counter_submit')));
    await tester.pumpAndSettle();
    expect(find.textContaining('reddetti'), findsOneWidget);
    expect(repo.slots[1]!.state.contracts.activeOwnListings, hasLength(1));

    // Alt kartı kapat ve ilk teklifi kabul et.
    await tester.tapAt(const Offset(195, 24));
    await tester.pumpAndSettle();
    final acceptButton = find.byKey(Key('offer_accept_${offer.id}'));
    await tester.ensureVisible(acceptButton);
    await tester.pumpAndSettle();
    await tester.tap(acceptButton);
    await tester.pumpAndSettle();
    final updated = repo.slots[1]!.state.contracts;
    expect(updated.activeOwnListings, isEmpty);
    expect(updated.agreedOwnListings, hasLength(1));
    expect(updated.agreedOwnListings.single.acceptedOffer!.npcId, offer.npcId);
    expect(updated.agreedOwnListings.single.acceptedOffer!.amountKurus, offer.amountKurus);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Borsa uygulamasında hisse alınır, portföy güncellenir ve hisse satılır', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await newGame(tester);

    // Yatırım için kuruluş kredisi çek (yeni oyun 0 TL ile başlar).
    await tester.tap(find.byKey(const Key('app_icon_bank_tarim')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kredi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kredi Al'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Krediyi Kullan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Krediyi Kullan'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('phone_home_button')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('app_icon_borsa')));
    await tester.pumpAndSettle();
    expect(find.text('PORTFÖY DEĞERİ'), findsOneWidget);
    final stock = loadTestContent().stocks.first;
    await tester.tap(find.byKey(Key('stock_row_${stock.symbol}')));
    await tester.pumpAndSettle();
    expect(find.byKey(Key('stock_chart_${stock.symbol}')), findsOneWidget);
    expect(find.byKey(Key('stock_dividend_${stock.symbol}')), findsOneWidget);
    expect(find.text('Şirket Haberleri'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('stock_qty_field')), '10');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('stock_buy_button')));
    await tester.pumpAndSettle();

    final bought = repo.slots[1]!.state;
    expect(bought.portfolio.holdings[stock.symbol]!.quantity, 10);
    expect(find.byKey(Key('holding_${stock.symbol}')), findsOneWidget);
    expect(find.text('10 adet ${stock.symbol}'), findsOneWidget);

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('stock_row_${stock.symbol}')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('stock_qty_field')), '4');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('stock_sell_button')));
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.portfolio.holdings[stock.symbol]!.quantity, 6);
    expect(find.text('6 adet ${stock.symbol}'), findsOneWidget);

    await tester.tap(find.byKey(const Key('borsa_tab_1')));
    await tester.pumpAndSettle();
    expect(find.text('Politika Faizi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Kamera fotoğraf çeker, galeriye kaydeder ve fotoğraf silinebilir', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await newGame(tester);

    await tester.tap(find.byKey(const Key('app_icon_kamera')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('camera_shutter')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('camera_scene_sokak')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('camera_shutter')));
    await tester.pumpAndSettle();

    final photos = repo.slots[1]!.state.phone.photos;
    expect(photos, hasLength(2));
    expect(photos.first.scene, 'sokak');
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('camera_gallery_button')));
    await tester.pumpAndSettle();
    expect(find.text('Galeri'), findsOneWidget);
    expect(find.text('2 fotoğraf'), findsOneWidget);
    await tester.tap(find.byKey(Key('delete_photo_${photos.first.id}')));
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.phone.photos, hasLength(1));
    expect(find.text('1 fotoğraf'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ana ekran sayfaları ve dock: 4 sabit uygulama, Şirketim ikinci sayfada', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await newGame(tester);

    for (final id in ['phone', 'safari', 'mail', 'settings']) {
      expect(find.byKey(Key('dock_app_$id')), findsOneWidget);
    }
    expect(find.byKey(const Key('dock_app_market')), findsNothing);
    expect(find.byKey(const Key('home_page_dot_0')), findsOneWidget);
    expect(find.byKey(const Key('home_page_dot_1')), findsOneWidget);
    expect(find.byKey(const Key('time_widget')), findsOneWidget);

    // iOS gibi yarım kalan kaydırma ortada kalmaz, en yakın sayfaya oturur.
    await tester.drag(find.byType(PageView), const Offset(-150, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('app_icon_whatsapp')), findsOneWidget, reason: 'Yarım kaydırma ilk sayfaya geri döner');
    await tester.drag(find.byType(PageView), const Offset(-260, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('app_icon_whatsapp')), findsNothing);
    expect(find.byKey(const Key('app_icon_company')), findsOneWidget);
    expect(find.byKey(const Key('weather_widget')), findsOneWidget);
    expect(find.byKey(const Key('time_widget')), findsNothing);

    final icon = find.byKey(const Key('app_icon_company'));
    await tester.tap(icon);
    await tester.pumpAndSettle();
    expect(find.text('Şirket nabzı'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('oyun saati durum çubuğunda görünür ve zaman bloğu harcanınca ilerler', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await newGame(tester);
    ProviderScope.containerOf(tester.element(find.byType(IsletmeApp))).read(timeSpeedProvider.notifier).state = 1;

    expect(tester.widget<Text>(find.byKey(const Key('status_bar_clock'))).data, '1 Ocak · 09:00');

    await tester.tap(find.byKey(const Key('home_page_dot_1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('app_icon_life')));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const Key('status_bar_clock'))).data, '1 Ocak · 09:00');

    await tester.ensureVisible(find.byKey(const Key('rest_at_home_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('rest_at_home_button')));
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.social.player.timeSlotsLeft, 3);
    expect(tester.widget<Text>(find.byKey(const Key('status_bar_clock'))).data, '1 Ocak · 12:00');

    await tester.tap(find.byKey(const Key('phone_home_button')));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const Key('status_bar_clock'))).data, '1 Ocak · 12:00');
    expect(tester.takeException(), isNull);
  });

  testWidgets('boşta oyun saati x1 (60×) hızıyla akar ve durum çubuğunda dakika olarak görünür', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await newGame(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(IsletmeApp)));
    container.read(timeSpeedProvider.notifier).state = 60;
    final before = container.read(gameSessionProvider).value!.state.time.absoluteGameMinutes;
    final label = tester.widget<Text>(find.byKey(const Key('status_bar_clock'))).data!;

    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 100));
    final after = container.read(gameSessionProvider).value!.state.time.absoluteGameMinutes;
    expect(after, greaterThan(before));
    expect(tester.widget<Text>(find.byKey(const Key('status_bar_clock'))).data, isNot(label));
    expect(tester.takeException(), isNull);
  });

  testWidgets('gelen arama Reddet ve Aç düğmeleriyle gelir; reddedilen arama cevapsız kalır', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await newGame(tester);

    for (var day = 0; day < 3; day++) {
      await advanceOneDay(tester);
      if (day < 2) {
        expect(find.byKey(const Key('incoming_call_status')), findsNothing);
      }
    }
    expect(find.byKey(const Key('incoming_call_banner')), findsOneWidget);
    expect(find.byKey(const Key('incoming_call_status')), findsOneWidget);
    expect(find.text('Gelen arama'), findsOneWidget);
    expect(find.byKey(const Key('incoming_call_accept')), findsOneWidget);
    expect(find.byKey(const Key('incoming_call_reject')), findsOneWidget);
    expect(find.byKey(const Key('time_widget')), findsOneWidget, reason: 'Arama tam ekran değil, üst balon');

    await tester.tap(find.byKey(const Key('incoming_call_reject')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('incoming_call_status')), findsNothing);
    final call = repo.slots[1]!.state.phone.calls.last;
    expect(call.outgoing, isFalse);
    expect(call.missed, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('gelen arama açılınca görüşme kaydı cevaplandı olur ve cevapsız bildirimi güncellenir', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await newGame(tester);

    for (var day = 0; day < 3; day++) {
      await advanceOneDay(tester);
    }
    expect(find.byKey(const Key('incoming_call_status')), findsOneWidget);
    await tester.tap(find.byKey(const Key('incoming_call_accept')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const Key('call_status')), findsOneWidget);
    expect(find.text('Görüşme sürüyor'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('00:03'), findsOneWidget);
    await tester.tap(find.byKey(const Key('call_end_button')));
    await tester.pumpAndSettle();

    final state = repo.slots[1]!.state;
    final call = state.phone.calls.last;
    expect(call.outgoing, isFalse);
    expect(call.missed, isFalse);
    expect(call.durationSeconds, 3);
    expect(state.phone.notifications.any((n) => n.body.contains('Cevapsız arama')), isFalse);
    expect(state.social.player.timeSlotsLeft, 3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Mail’deki ödeme bildirimi banka seçilerek ödenir; banka uygulaması hazır transferle açılır', (tester) async {
    final content = loadTestContent();
    var state = runDays(content, newTestGame(content), 5).state;
    final rentMsg = state.inbox.firstWhere((m) => m.title == 'Ödeme yapılamadı: Kira ödemesi');
    final rentDue = -state.finance.balance(Accounts.rentPayable);
    expect(rentDue, greaterThan(0));
    state = BankCommands.takeLoan(
      base: state,
      content: content,
      bankId: 'bank_tarim',
      amountKurus: 10000000,
      termMonths: 12,
    ).state;
    final balanceBefore = state.banking.demandOf('bank_tarim');

    final repo = MemoryGameRepository();
    await repo.createSlot(slotId: 1, name: 'Mail', initialState: state);
    await pumpApp(tester, repo);
    await tester.tap(find.text('Devam Et').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dock_app_mail')));
    await tester.pumpAndSettle();

    final item = find.byKey(Key('mail_item_${rentMsg.id}'));
    await tester.ensureVisible(item);
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: item, matching: find.text('Ödeme yapılamadı: Kira ödemesi')));
    await tester.pumpAndSettle();
    expect(find.text('Mail'), findsWidgets, reason: 'Mail uygulaması içinde kalınır');
    expect(find.byKey(const Key('mail_detail_pay')), findsOneWidget);

    await tester.tap(find.byKey(const Key('mail_detail_pay')));
    await tester.pumpAndSettle();
    expect(find.text('Bankayı Seç'), findsOneWidget);
    expect(find.byKey(const Key('mail_pay_bank_bank_netpara')), findsOneWidget);
    await tester.tap(find.byKey(const Key('mail_pay_bank_bank_tarim')));
    await tester.pumpAndSettle();

    expect(find.text('Ödeme Gönder'), findsOneWidget);
    expect(find.byKey(const Key('iban_send_submit')), findsOneWidget);
    expect(find.byKey(const Key('iban_amount_field')), findsNothing, reason: 'Alanlar hazır doldurulmuş, yalnızca Gönder kalır');
    expect(find.text('Ödeme Gönder'), findsOneWidget);

    await tester.tap(find.byKey(const Key('iban_send_submit')));
    await tester.pumpAndSettle();
    final after = repo.slots[1]!.state;
    expect(after.finance.balance(Accounts.rentPayable), 0);
    expect(after.banking.demandOf('bank_tarim'), balanceBefore - rentDue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('her banka uygulamasının kredi başvurusu yalnızca kendi şartlarını gösterir', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await newGame(tester);

    Future<void> closeSheet() async {
      await tester.tapAt(const Offset(195, 24));
      await tester.pumpAndSettle();
    }

    // Tarım Bankası
    await tester.tap(find.byKey(const Key('app_icon_bank_tarim')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kredi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kredi Al'));
    await tester.pumpAndSettle();
    expect(find.text('Kuruluş Kredisi'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('loan_terms_bank_name'))).data, 'Tarım Bankası');
    expect(find.text('NetPara'), findsNothing);
    expect(find.text('Emek Bankası'), findsNothing);
    expect(find.textContaining('850'), findsWidgets);
    await closeSheet();
    await tester.tap(find.byKey(const Key('phone_home_button')));
    await tester.pumpAndSettle();

    // NetPara
    await tester.tap(find.byKey(const Key('app_icon_bank_netpara')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kredi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kredi Al'));
    await tester.pumpAndSettle();
    expect(find.text('NetPara Kuruluş Kredisi'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('loan_terms_bank_name'))).data, 'NetPara');
    expect(find.text('Tarım Bankası'), findsNothing);
    expect(find.text('Emek Bankası'), findsNothing);
    expect(find.textContaining('1250'), findsWidgets);
    await closeSheet();
    await tester.tap(find.byKey(const Key('phone_home_button')));
    await tester.pumpAndSettle();

    // Emek Bankası
    await tester.tap(find.byKey(const Key('app_icon_bank_emek')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kredi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kredi Al'));
    await tester.pumpAndSettle();
    expect(find.text('Emek Kuruluş Kredisi'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('loan_terms_bank_name'))).data, 'Emek Bankası');
    expect(find.text('Tarım Bankası'), findsNothing);
    expect(find.text('NetPara'), findsNothing);
    expect(find.byKey(const Key('emek_term_6')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Telefon uygulamasında “Şu konuda konuş” tuşuyla arama yapılır ve sorun çözülür', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await newGame(tester);

    await tester.tap(find.byKey(const Key('dock_app_phone')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('phone_tab_contacts')));
    await tester.pumpAndSettle();
    final ayse = find.byKey(const Key('contact_npc_ayse'));
    await tester.ensureVisible(ayse);
    await tester.pumpAndSettle();
    await tester.tap(ayse);
    await tester.pumpAndSettle();
    expect(find.text('Şu konuda konuş'), findsOneWidget);
    final topicButton = find.byKey(const Key('call_topic_npc_ayse_moral_konus'));
    await tester.ensureVisible(topicButton);
    await tester.pumpAndSettle();
    await tester.tap(topicButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('call_topic_label')), findsOneWidget);
    expect(find.textContaining('Moralini yükselt'), findsOneWidget);
    final satBefore = 70;
    await tester.pump(const Duration(seconds: 2));
    await tester.tap(find.byKey(const Key('call_end_button')));
    await tester.pumpAndSettle();

    final state = repo.slots[1]!.state;
    expect(state.social.player.timeSlotsLeft, 3);
    expect(state.phone.calls.any((c) => c.npcId == 'npc_ayse'), isTrue);
    expect(state.employees.first.satisfaction, greaterThan(satBefore));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Tube uygulamasında reklam izlenir, reklam geliri kazanılır ve günlük hak azalır', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await newGame(tester);

    await tester.tap(find.byKey(const Key('home_page_dot_1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('app_icon_tube')));
    await tester.pumpAndSettle();
    expect(find.text('Tube'), findsWidgets);
    expect(find.textContaining('3/3'), findsOneWidget);
    final cashBefore = repo.slots[1]!.state.finance.balance(Accounts.cash);

    await tester.tap(find.byKey(const Key('tube_ad_watch')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('tube_ad_player')), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tube_ad_done')), findsOneWidget);
    await tester.tap(find.byKey(const Key('tube_ad_close')));
    await tester.pumpAndSettle();

    final state = repo.slots[1]!.state;
    expect(state.tube.totalAdsWatched, 1);
    expect(state.tube.totalRewardKurus, 2500);
    expect(state.finance.balance(Accounts.cash), cashBefore + 2500);
    expect(state.finance.balance(Accounts.adRevenue), -2500);
    expect(find.textContaining('2/3'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Garaj uygulamasında sıfır araç alınır, satılır; galeri kurulup stok eklenir', (tester) async {
    final content = loadTestContent();
    final repo = MemoryGameRepository();
    await repo.createSlot(slotId: 1, name: 'Garaj', initialState: fundedTestGame(content));
    await pumpApp(tester, repo);
    await tester.tap(find.text('Devam Et').first);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('home_page_dot_1')));
    await tester.pumpAndSettle();
    final garageIcon = find.byKey(const Key('app_icon_garage'));
    await tester.ensureVisible(garageIcon);
    await tester.pumpAndSettle();
    await tester.tap(garageIcon);
    await tester.pumpAndSettle();
    expect(find.text('Kişisel garajın'), findsOneWidget);

    await tester.tap(find.byKey(const Key('garage_tab_1')));
    await tester.pumpAndSettle();
    final buy = find.byKey(const Key('buy_car_car_kivilcim'));
    await tester.ensureVisible(buy);
    await tester.pumpAndSettle();
    await tester.tap(buy);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Satın Al').last);
    await tester.pumpAndSettle();
    var state = repo.slots[1]!.state;
    expect(state.vehicles.personal, hasLength(1));
    expect(state.finance.balance(Accounts.vehicles), greaterThan(0));
    final vehicleId = state.vehicles.personal.single.id;

    await tester.tap(find.byKey(const Key('garage_tab_0')));
    await tester.pumpAndSettle();
    final sell = find.byKey(Key('sell_vehicle_$vehicleId'));
    await tester.ensureVisible(sell);
    await tester.pumpAndSettle();
    await tester.tap(sell);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sat').last);
    await tester.pumpAndSettle();
    state = repo.slots[1]!.state;
    expect(state.vehicles.vehicles, isEmpty);
    // Satış bildirimi balonu kapanana kadar bekle; başlık sekmelerini örtmesin.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('garage_tab_3')));
    await tester.pumpAndSettle();
    final openGallery = find.byKey(const Key('gallery_open_button'));
    await tester.ensureVisible(openGallery);
    await tester.pumpAndSettle();
    await tester.tap(openGallery);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Galeriyi Kur'));
    await tester.pumpAndSettle();
    state = repo.slots[1]!.state;
    expect(state.vehicles.galleryOpen, isTrue);
    expect(find.text('Galeri stoğum'), findsOneWidget);

    final galleryBuy = find.byKey(const Key('gallery_buy_car_kivilcim'));
    await tester.ensureVisible(galleryBuy);
    await tester.pumpAndSettle();
    await tester.tap(galleryBuy);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Stoğa Al').last);
    await tester.pumpAndSettle();
    state = repo.slots[1]!.state;
    expect(state.vehicles.gallery, hasLength(1));
    await tester.tap(find.byKey(const Key('garage_tab_0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('garage_tab_3')));
    await tester.pumpAndSettle();
    final listButton = find.text('Satışa Çıkar');
    await tester.ensureVisible(listButton);
    await tester.pumpAndSettle();
    await tester.tap(listButton);
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.vehicles.gallery.single.listedForSale, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Sanayi ustasıyla WhatsApp’ta mesajlaşarak araç bakımı yapılır', (tester) async {
    final content = loadTestContent();
    var initial = fundedTestGame(content);
    initial = VehicleCommands.buyNewCar(base: initial, content: content, carId: 'car_kivilcim').state;
    initial.vehicles.vehicles.first.condition = 45;
    final repo = MemoryGameRepository();
    await repo.createSlot(slotId: 1, name: 'Usta', initialState: initial);
    await pumpApp(tester, repo);
    await tester.tap(find.text('Devam Et').first);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('app_icon_whatsapp')));
    await tester.pumpAndSettle();
    final mehmetRow = find.byKey(const Key('chat_row_npc_usta_mehmet'));
    await tester.dragUntilVisible(mehmetRow, find.byType(ListView).last, const Offset(0, -280));
    await tester.pumpAndSettle();
    await tester.tap(mehmetRow);
    await tester.pumpAndSettle();
    expect(find.textContaining('Sanayi Ustası'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('chat_message_field')), 'durum');
    await tester.tap(find.byKey(const Key('chat_send_button')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Kıvılcım 1.2'), findsWidgets);

    await tester.enterText(find.byKey(const Key('chat_message_field')), 'bakım yap');
    await tester.tap(find.byKey(const Key('chat_send_button')));
    await tester.pumpAndSettle();
    final state = repo.slots[1]!.state;
    expect(state.vehicles.personal.single.condition, 100);
    expect(state.social.messages.last.text, contains('hazır'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('banka hesapları ayrı bakiyeleri gösterir; para istenen hesapta tutulur', (tester) async {
    final content = loadTestContent();
    var initial = fundedTestGame(content);
    initial = BankingCommands.openDemandAccount(base: initial, content: content, bankId: 'bank_tarim').state;
    initial = BankingCommands.depositToDemand(base: initial, content: content, bankId: 'bank_tarim', amountKurus: 1000000).state;
    initial = BankingCommands.openDemandAccount(base: initial, content: content, bankId: 'bank_netpara').state;
    initial = BankingCommands.depositToDemand(base: initial, content: content, bankId: 'bank_netpara', amountKurus: 3000000).state;
    final repo = MemoryGameRepository();
    await repo.createSlot(slotId: 1, name: 'Banka', initialState: initial);
    await pumpApp(tester, repo);
    await tester.tap(find.text('Devam Et').first);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('app_icon_bank_tarim')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tarim_demand_balance')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('tarim_demand_balance'))).data, '10.000 TL');
    await tester.tap(find.byKey(const Key('phone_home_button')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('app_icon_bank_netpara')));
    await tester.pumpAndSettle();
    expect(find.text('₺30.000'), findsWidgets);
    expect(find.text('₺10.000'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('yeni oyun sistem uygulamalarıyla başlar; AppMarket’ten uygulama iner ve uzun basıp sürükleyerek yer değiştirilir', (tester) async {
    final repo = MemoryGameRepository(legacyHome: false);
    await pumpApp(tester, repo);
    await newGame(tester);

    expect(find.byKey(const Key('app_icon_appmarket')), findsOneWidget);
    expect(find.byKey(const Key('app_icon_whatsapp')), findsNothing);
    expect(find.byKey(const Key('app_icon_network')), findsNothing);
    expect(repo.slots[1]!.state.businessStarted, isFalse);

    // Uzun basıp sürükleyerek Kamera ile AppMarket’in yerini değiştir.
    final beforeApp = repo.slots[1]!.state.phone.layout.itemFor('app:appmarket')!;
    final beforeCam = repo.slots[1]!.state.phone.layout.itemFor('app:kamera')!;
    final start = tester.getCenter(find.byKey(const Key('app_icon_kamera')));
    final end = tester.getCenter(find.byKey(const Key('app_icon_appmarket')));
    final gesture = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 650));
    await gesture.moveTo(end);
    await tester.pump(const Duration(milliseconds: 250));
    await gesture.up();
    await tester.pumpAndSettle();
    final afterLayout = repo.slots[1]!.state.phone.layout;
    expect(afterLayout.itemFor('app:kamera')!.col, beforeApp.col);
    expect(afterLayout.itemFor('app:appmarket')!.col, beforeCam.col);

    // AppMarket’ten NetWork. indir.
    await tester.tap(find.byKey(const Key('app_icon_appmarket')));
    await tester.pumpAndSettle();
    final installNetwork = find.byKey(const Key('appmarket_install_network'));
    for (var i = 0; i < 4 && installNetwork.evaluate().isEmpty; i++) {
      await tester.drag(find.byType(ListView).last, const Offset(0, -260));
      await tester.pumpAndSettle();
    }
    await tester.tap(installNetwork);
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.phone.layout.isInstalled('network'), isTrue);
    expect(find.byKey(const Key('appmarket_open_network')), findsOneWidget);

    // Widget sekmesinden hava durumunu kaldır ve tekrar ekle.
    await tester.tap(find.byKey(const Key('appmarket_tab_1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('appmarket_remove_weather')));
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.phone.layout.hasWidget('weather'), isFalse);
    await tester.tap(find.byKey(const Key('appmarket_widget_weather')));
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.phone.layout.hasWidget('weather'), isTrue);

    await tester.tap(find.byKey(const Key('phone_home_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('app_icon_network')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('NetWork.’ta profil düzenlenir, işe başvurulur, teklif kabul edilip vardiya çalışılır', (tester) async {
    final content = loadTestContent();
    var initial = NewGameFactory.create(content: content, seed: 42, individualStart: true, legacyAllApps: true);
    initial = BankingCommands.openDemandAccount(base: initial, content: content, bankId: 'bank_tarim').state;
    final repo = MemoryGameRepository(legacyHome: false);
    await repo.createSlot(slotId: 1, name: 'Kariyer', initialState: initial);
    await pumpApp(tester, repo);
    await tester.tap(find.text('Devam Et').first);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('app_icon_network')));
    await tester.pumpAndSettle();
    expect(find.text('NetWork.'), findsWidgets);

    // Profil düzenle
    await tester.tap(find.byKey(const Key('network_tab_2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('network_edit_profile')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('network_profile_name')), 'Deniz Yılmaz');
    await tester.tap(find.byKey(const Key('network_profile_save')));
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.career.fullName, 'Deniz Yılmaz');

    // İlanlara dön ve kasiyerlik ilanına başvur.
    await tester.tap(find.byKey(const Key('network_tab_0')));
    await tester.pumpAndSettle();
    final apply = find.byKey(const Key('network_apply_job_market_cashier'));
    await tester.scrollUntilVisible(apply, 180, scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    await tester.tap(apply);
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.career.applications, hasLength(1));

    // Ertesi gün değerlendirme kabul eder.
    await tester.tap(find.byKey(const Key('phone_home_button')));
    await tester.pumpAndSettle();
    await advanceOneDay(tester);
    expect(repo.slots[1]!.state.career.applications.single.status, 'accepted');

    await tester.tap(find.byKey(const Key('app_icon_network')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('network_tab_1')));
    await tester.pumpAndSettle();
    final appId = repo.slots[1]!.state.career.applications.single.id;
    await tester.tap(find.byKey(Key('network_accept_$appId')));
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.career.employedJobId, 'job_market_cashier');
    // NetWork. artık yalnızca iş bulma; detaylar İşim uygulamasında.
    await tester.tap(find.byKey(const Key('network_tab_0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('network_open_myjob')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('myjob_screen')), findsOneWidget);
    expect(find.byKey(const Key('myjob_current_job')), findsOneWidget);
    expect(find.text('Market Kasiyeri'), findsWidgets);
    expect(tester.widget<Text>(find.byKey(const Key('myjob_work_hours'))).data, '09:00–18:00');
    final bankChip = find.byKey(const Key('myjob_salary_bank_bank_tarim'));
    await tester.scrollUntilVisible(bankChip, 180, scrollable: find.descendant(of: find.byKey(const Key('myjob_list')), matching: find.byType(Scrollable)));
    await tester.pumpAndSettle();
    await tester.tap(bankChip);
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.career.salaryBankId, 'bank_tarim');
    final leaveChip = find.byKey(const Key('myjob_leave_3'));
    await tester.scrollUntilVisible(leaveChip, 180, scrollable: find.descendant(of: find.byKey(const Key('myjob_list')), matching: find.byType(Scrollable)));
    await tester.pumpAndSettle();
    await tester.tap(leaveChip);
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.career.weeklyLeaveDay, 3);
    final work = find.byKey(const Key('myjob_work_shift'));
    await tester.scrollUntilVisible(work, -180, scrollable: find.descendant(of: find.byKey(const Key('myjob_list')), matching: find.byType(Scrollable)));
    await tester.pumpAndSettle();
    // Gece yarısı olduğu için iş saatleri dışında vardiya başlatılamaz.
    expect(tester.widget<ButtonStyleButton>(work).onPressed, isNull);
    expect(find.byKey(const Key('myjob_shift_reason')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('İşim: maaş hesabı, izin tercihi, zam talebi ve vardiya çalışılır', (tester) async {
    final content = loadTestContent();
    final job = content.job('job_market_cashier');
    final initial = NewGameFactory.create(content: content, seed: 42, individualStart: true, legacyAllApps: true);
    initial.career.employedJobId = job.id;
    initial.career.employedSinceDay = 1;
    initial.career.salaryBankId = 'bank_tarim';
    initial.career.shiftsWorked = 5;
    initial.career.weeklyLeaveDay = 1;
    initial.banking.demandBalances['bank_tarim'] = 0;
    initial.worldMap.lat = job.workplaceLat;
    initial.worldMap.lon = job.workplaceLon;
    initial.time.absoluteGameMinutes = job.workStartMinute;
    final repo = MemoryGameRepository(legacyHome: false);
    await repo.createSlot(slotId: 1, name: 'İşim', initialState: initial);
    await pumpApp(tester, repo);
    await tester.tap(find.text('Devam Et').first);
    await tester.pumpAndSettle();
    final isimIcon = find.byKey(const Key('app_icon_isim'));
    if (isimIcon.evaluate().isEmpty) {
      await tester.drag(find.byType(PageView).first, const Offset(-320, 0));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const Key('app_icon_isim')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('myjob_screen')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('myjob_work_hours'))).data, '09:00–18:00');
    expect(tester.widget<Text>(find.byKey(const Key('myjob_commute_info'))).data, 'İş yerindesin');

    // Haftalık izin günü tercihi.
    final leaveChip = find.byKey(const Key('myjob_leave_2'));
    await tester.scrollUntilVisible(leaveChip, 180, scrollable: find.descendant(of: find.byKey(const Key('myjob_list')), matching: find.byType(Scrollable)));
    await tester.pumpAndSettle();
    await tester.tap(leaveChip);
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.career.weeklyLeaveDay, 2);

    // Zam talebi (5 vardiya çalışmış).
    final raiseButton = find.byKey(const Key('myjob_request_raise'));
    await tester.scrollUntilVisible(raiseButton, 180, scrollable: find.descendant(of: find.byKey(const Key('myjob_list')), matching: find.byType(Scrollable)));
    await tester.pumpAndSettle();
    expect(tester.widget<ButtonStyleButton>(raiseButton).onPressed, isNotNull);
    await tester.tap(raiseButton);
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.career.salaryRaiseBps, 1000);

    // Vardiya çalış.
    final work = find.byKey(const Key('myjob_work_shift'));
    await tester.scrollUntilVisible(work, -180, scrollable: find.descendant(of: find.byKey(const Key('myjob_list')), matching: find.byType(Scrollable)));
    await tester.pumpAndSettle();
    expect(tester.widget<ButtonStyleButton>(work).onPressed, isNotNull);
    await tester.tap(work);
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.time.activeActionId, 'work_shift');
    // 8 saat 30 dk vardiya: x1 eylem hızında (3600×) ~8,5 gerçek saniye sürer.
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    final state = repo.slots[1]!.state;
    expect(state.time.activeActionId, isNull);
    expect(state.career.shiftsWorked, 6);
    expect(state.banking.demandOf('bank_tarim'), job.dailyWageWithRaiseBps(1000));
    expect(state.social.player.timeSlotsLeft, 3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('İşim ekranında ek mesai teklifi kabul edilir ve ek ücret yatırılır', (tester) async {
    final content = loadTestContent();
    final job = content.job('job_market_cashier');
    var initial = NewGameFactory.create(content: content, seed: 42, individualStart: true, legacyAllApps: true);
    initial = BankingCommands.openDemandAccount(base: initial, content: content, bankId: 'bank_emek').state;
    initial.career.employedJobId = job.id;
    initial.career.employedSinceDay = 1;
    initial.career.salaryBankId = 'bank_emek';
    initial.career.overtimeOfferDay = initial.day;
    initial.career.overtimeOfferMinutes = 120;
    initial.career.overtimeOfferPayKurus = job.overtimePayKurus(0, 120);
    initial.career.overtimeOfferJobId = job.id;
    initial.career.overtimeAccepted = false;
    initial.banking.demandBalances['bank_emek'] = 0;
    initial.worldMap.lat = job.workplaceLat;
    initial.worldMap.lon = job.workplaceLon;
    initial.time.absoluteGameMinutes = job.workStartMinute;
    final repo = MemoryGameRepository(legacyHome: false);
    await repo.createSlot(slotId: 1, name: 'Mesai', initialState: initial);
    await pumpApp(tester, repo);
    await tester.tap(find.text('Devam Et').first);
    await tester.pumpAndSettle();
    final isimIcon = find.byKey(const Key('app_icon_isim'));
    if (isimIcon.evaluate().isEmpty) {
      await tester.drag(find.byType(PageView).first, const Offset(-320, 0));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const Key('app_icon_isim')));
    await tester.pumpAndSettle();
    expect(find.text('Ek Mesai Teklifi'), findsOneWidget);
    final accept = find.byKey(const Key('myjob_overtime_accept'));
    expect(tester.widget<ButtonStyleButton>(accept).onPressed, isNotNull);
    await tester.tap(accept);
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.time.activeActionId, 'work_overtime');
    expect(repo.slots[1]!.state.career.overtimeAccepted, isTrue);
    await tester.pump(const Duration(seconds: 125));
    await tester.pumpAndSettle();
    final state = repo.slots[1]!.state;
    expect(state.time.activeActionId, isNull);
    expect(state.career.overtimeShiftsWorked, 1);
    expect(state.career.overtimeOfferDay, -1);
    expect(state.banking.demandOf('bank_emek'), job.overtimePayKurus(0, 120));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Sağlık uygulamasında Uyu düğmesi uyku eylemini başlatır', (tester) async {
    final content = loadTestContent();
    final initial = giveHome(NewGameFactory.create(content: content, seed: 42, individualStart: true, legacyAllApps: true));
    final home = content.buildingsById['b_kadikoy_02']!;
    initial.worldMap.lat = home.lat;
    initial.worldMap.lon = home.lon;
    final repo = MemoryGameRepository(legacyHome: false);
    await repo.createSlot(slotId: 1, name: 'Uyku', initialState: initial);
    await pumpApp(tester, repo);
    await tester.tap(find.text('Devam Et').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('app_icon_saglik')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('health_sleep_button')), findsOneWidget);
    expect(find.byKey(const Key('health_sleep_efficiency')), findsOneWidget);
    expect(find.textContaining('Sağlık'), findsWidgets);
    await tester.tap(find.byKey(const Key('health_sleep_button')));
    await tester.pumpAndSettle();
    final state = repo.slots[1]!.state;
    expect(state.time.activeActionId, 'sleep');
    expect(find.textContaining('Uyuyorsun'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('WhattApp konum mesajındaki Git düğmesi haritada hedefi açar', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await newGame(tester);
    await tester.tap(find.byKey(const Key('app_icon_whatsapp')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('chat_row_npc_anne')));
    await tester.pumpAndSettle();
    final konum = find.byKey(const Key('chat_option_konum'));
    await tester.ensureVisible(konum);
    await tester.pumpAndSettle();
    await tester.tap(konum);
    await tester.pumpAndSettle();
    final message = repo.slots[1]!.state.social.messages.last;
    expect(message.actionKind, 'location');
    final label = message.actionData!['label'] as String;
    final go = find.byKey(Key('chat_go_${message.id}'));
    expect(go, findsOneWidget);
    await tester.tap(go);
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2000)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('harita_map')), findsOneWidget);
    expect(find.byKey(const Key('map_route_card')), findsOneWidget);
    expect(find.textContaining(label), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Sahibinden ilan detayındaki Haritada Gör haritayı konuma odaklar', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await newGame(tester);
    await tester.tap(find.byKey(const Key('app_icon_classifieds')));
    await tester.pumpAndSettle();
    final card = find.byKey(const ValueKey('property_card_prop_merkez'));
    await tester.scrollUntilVisible(card, 180, scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();
    final mapButton = find.byKey(const Key('detail_map_prop_merkez'));
    await tester.ensureVisible(mapButton);
    await tester.pumpAndSettle();
    await tester.tap(mapButton);
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2000)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('harita_map')), findsOneWidget);
    expect(find.byKey(const Key('map_route_card')), findsOneWidget);
    expect(find.textContaining('Nar Market Merkez'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Mail detayındaki Haritada Gör ilgili konumu haritada açar', (tester) async {
    final content = loadTestContent();
    final initial = NewGameFactory.create(content: content, seed: 42, individualStart: true, legacyAllApps: true);
    initial.inbox.add(InboxMessage(
      id: 'msg_test_map',
      day: 1,
      category: 'genel',
      severity: 'info',
      title: 'Kira sözleşmesi hatırlatması',
      body: 'Mevcut dükkânının konumunu haritada görebilirsin.',
      target: 'contracts',
    ));
    final repo = MemoryGameRepository(legacyHome: false);
    await repo.createSlot(slotId: 1, name: 'Mail', initialState: initial);
    await pumpApp(tester, repo);
    await tester.tap(find.text('Devam Et').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dock_app_mail')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('mail_item_msg_test_map')));
    await tester.pumpAndSettle();
    final mapButton = find.byKey(const Key('mail_detail_map'));
    await tester.ensureVisible(mapButton);
    await tester.pumpAndSettle();
    await tester.tap(mapButton);
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2000)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('harita_map')), findsOneWidget);
    expect(find.byKey(const Key('map_route_card')), findsOneWidget);
    expect(find.textContaining('Nar Market Merkez'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Harita uygulaması gerçek İstanbul haritasını, satılık binaları ve OSM atfını gösterir', (tester) async {
    final repo = MemoryGameRepository(legacyHome: false);
    await pumpApp(tester, repo);
    await newGame(tester);
    await tester.tap(find.byKey(const Key('app_icon_appmarket')));
    await tester.pumpAndSettle();
    final install = find.byKey(const Key('appmarket_install_harita'));
    for (var i = 0; i < 12 && install.evaluate().isEmpty; i++) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -320));
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(install);
    await tester.pumpAndSettle();
    await tester.tap(install);
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.phone.layout.isInstalled('harita'), isTrue);
    await tester.tap(find.byKey(const Key('phone_home_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('app_icon_harita')));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2500)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('harita_map')), findsOneWidget);
    expect(find.byKey(const Key('map_places_menu')), findsOneWidget);
    expect(find.textContaining('İstanbul'), findsWidgets);
    expect(find.textContaining('OpenStreetMap'), findsOneWidget);
    expect(find.textContaining('Kadıköy'), findsWidgets);
    await tester.tap(find.byKey(const Key('map_reset')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('map_zoom_in')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('map_zoom_out')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('map_rotate')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('map_reset')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('map_locate')));
    await tester.pumpAndSettle();
    for (var i = 0; i < 8; i++) {
      await tester.tap(find.byKey(const Key('map_zoom_in')));
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('banka uygulamasında banka kartı ve kredi kartı başvurusu yapılır; kart bilgileri görünür', (tester) async {
    final content = loadTestContent();
    var initial = NewGameFactory.create(content: content, seed: 42, individualStart: true, legacyAllApps: true);
    initial = BankingCommands.openDemandAccount(base: initial, content: content, bankId: 'bank_tarim').state;
    final repo = MemoryGameRepository(legacyHome: false);
    await repo.createSlot(slotId: 1, name: 'Kart', initialState: initial);
    await pumpApp(tester, repo);
    await tester.tap(find.text('Devam Et').first);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('app_icon_bank_tarim')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kartlar'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('card_apply_debit_bank_tarim')));
    await tester.pumpAndSettle();
    var cards = repo.slots[1]!.state.banking.cards;
    expect(cards, hasLength(1));
    final debit = cards.single;
    expect(debit.type, 'debit');
    final numberWidget = tester.widget<Text>(find.byKey(Key('card_number_${debit.id}')));
    expect(numberWidget.data, contains(' '));
    expect(numberWidget.data!.replaceAll(' ', '').length, 16);
    expect(find.text(debit.cvv), findsOneWidget);

    final applyCredit = find.byKey(const Key('card_apply_credit_bank_tarim'));
    await tester.ensureVisible(applyCredit);
    await tester.pumpAndSettle();
    await tester.tap(applyCredit);
    await tester.pumpAndSettle();
    cards = repo.slots[1]!.state.banking.cards;
    expect(cards, hasLength(2));
    expect(cards.any((c) => c.isCredit), isTrue);
    expect(tester.takeException(), isNull);
  });
}
