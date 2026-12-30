import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/app/app.dart';
import 'package:is_simulasyonu/application/session/providers.dart';
import 'package:is_simulasyonu/core/money.dart';
import 'package:is_simulasyonu/domain/commands/contract_commands.dart';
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
  }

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

    // Ana ekrana dön, üstten aşağı çekerek bildirim merkezini aç.
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('os_banner')), findsNothing);
    await tester.tap(find.byKey(const Key('phone_home_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('advance_day_button')), findsOneWidget);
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

    await tester.tap(find.byKey(const Key('advance_day_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tamam'));
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.day, 1);
    expect(find.byKey(const Key('advance_day_button')), findsOneWidget);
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
      await tester.tap(find.byKey(const Key('advance_day_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tamam'));
      await tester.pumpAndSettle();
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

  testWidgets('Devam Et 4 uygulamalık kare widget olarak 1. sayfada kalır; 2. sayfada hava durumu widget’ı vardır', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await newGame(tester);

    final advance = find.byKey(const Key('advance_day_button'));
    expect(advance, findsOneWidget);
    expect(find.byKey(const Key('weather_widget')), findsNothing);
    final advanceSize = tester.getSize(advance);
    expect(advanceSize.width, greaterThan(160));
    expect(advanceSize.height, greaterThan(170));
    expect(advanceSize.width, lessThan(advanceSize.height + 1), reason: 'Kare (2x2) widget');

    await tester.drag(find.byType(PageView), const Offset(-280, 0));
    await tester.pumpAndSettle();
    expect(advance, findsNothing, reason: 'Devam Et sayfayla birlikte kayar, sabit kalmaz');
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
    expect(find.text('Son Aramalar · 1'), findsOneWidget);
    expect(find.text('3 sn'), findsWidgets);

    // Arama süresi her görüşmede değişkenlik gösterebilir (sayaç gerçek zamanlı).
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
    expect(find.byKey(const Key('advance_day_button')), findsOneWidget);

    // iOS gibi yarım kalan kaydırma ortada kalmaz, en yakın sayfaya oturur.
    await tester.drag(find.byType(PageView), const Offset(-150, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('app_icon_whatsapp')), findsOneWidget, reason: 'Yarım kaydırma ilk sayfaya geri döner');
    await tester.drag(find.byType(PageView), const Offset(-260, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('app_icon_whatsapp')), findsNothing);
    expect(find.byKey(const Key('app_icon_company')), findsOneWidget);
    expect(find.byKey(const Key('weather_widget')), findsOneWidget);
    expect(find.byKey(const Key('advance_day_button')), findsNothing);

    final icon = find.byKey(const Key('app_icon_company'));
    await tester.tap(icon);
    await tester.pumpAndSettle();
    expect(find.text('Şirket nabzı'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
