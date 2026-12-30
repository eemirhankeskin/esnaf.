import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/app/app.dart';
import 'package:is_simulasyonu/application/session/providers.dart';

import 'support/fakes.dart';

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

    // Ana ekrana dön, üstten aşağı çekerek bildirim merkezini aç.
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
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

    // iOS gibi yarım kalan kaydırma ortada kalmaz, en yakın sayfaya oturur.
    await tester.drag(find.byType(PageView), const Offset(-150, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('app_icon_whatsapp')), findsOneWidget, reason: 'Yarım kaydırma ilk sayfaya geri döner');
    await tester.drag(find.byType(PageView), const Offset(-260, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('app_icon_whatsapp')), findsNothing);
    expect(find.byKey(const Key('app_icon_company')), findsOneWidget);

    final icon = find.byKey(const Key('app_icon_company'));
    await tester.tap(icon);
    await tester.pumpAndSettle();
    expect(find.text('Şirket nabzı'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
