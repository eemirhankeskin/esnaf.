import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/app/app.dart';
import 'package:is_simulasyonu/application/session/providers.dart';
import 'package:is_simulasyonu/domain/commands/banking_commands.dart';
import 'package:is_simulasyonu/domain/commands/card_commands.dart';
import 'package:is_simulasyonu/domain/entities/finance.dart';
import 'package:is_simulasyonu/domain/entities/social.dart';
import 'package:is_simulasyonu/domain/commands/map_commands.dart';
import 'package:is_simulasyonu/domain/commands/os_commands.dart';
import 'package:is_simulasyonu/domain/engine/new_game_factory.dart';
import 'package:is_simulasyonu/domain/map/map_travel.dart';
import 'package:is_simulasyonu/domain/social/social_ops.dart';
import 'package:is_simulasyonu/features/os/os_banner.dart';

import 'support/fakes.dart';
import 'test_helpers.dart';

void main() {
  Future<void> openApp(WidgetTester tester, String id) async {
    if (id == 'bank') id = 'bank_tarim';
    Future<bool> tryDock() async {
      final dock = find.byKey(Key('dock_app_$id'));
      if (dock.evaluate().isEmpty) return false;
      await tester.tap(dock);
      await tester.pumpAndSettle();
      return true;
    }

    if (await tryDock()) return;
    final home = find.byKey(const Key('phone_home_button'));
    if (home.evaluate().isNotEmpty) {
      await tester.tap(home);
      await tester.pumpAndSettle();
    }
    if (await tryDock()) return;
    final icon = find.byKey(Key('app_icon_$id'));
    // Ana ekran sayfaları PageView ile otomatik oturur; ikonun olduğu sayfaya geç.
    for (var page = 0; page < 2 && icon.evaluate().isEmpty; page++) {
      final dot = find.byKey(Key('home_page_dot_$page'));
      if (dot.evaluate().isNotEmpty) {
        await tester.tap(dot);
        await tester.pumpAndSettle();
      }
    }
    await tester.ensureVisible(icon);
    await tester.pumpAndSettle();
    await tester.tap(icon);
    await tester.pumpAndSettle();
  }

  Future<void> goHome(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('phone_home_button')));
    await tester.pumpAndSettle();
  }

  // Yeni gün bildirimleri 2 dakikalık pencerede damla damla gelir; testte
  // bekleyen balonları ve zamanlayıcıları tüketmek için sanal saati ilerlet.
  Future<void> drainDayDelivery(WidgetTester tester) async {
    for (var second = 0; second < 125; second++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  }

  /// Zaman widget'ındaki hız düğmesiyle 3600×'e çıkarıp gece 00:00'ı aşarak
  /// günün otomatik kapanmasını ve günlük raporu tetikler.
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

  testWidgets('iPhone 13 boyutunda yeni oyun, yaşam, sipariş, gün ilerletme ve sekmeler', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);

    expect(find.text('esnaf.'), findsOneWidget);
    expect(find.text('İş ve Yaşam Simülasyonu'), findsOneWidget);
    expect(find.text('Merhaba, Patron'), findsOneWidget);
    expect(find.text('₺0'), findsOneWidget, reason: 'Yeni oyun sıfır sermayeyle başlar');
    expect(find.text('Sıfır sermaye · kuruluş kredisiyle ilk adım'), findsOneWidget);
    expect(find.text('Yeni Oyun'), findsNWidgets(3));

    await tester.tap(find.text('Yeni Oyun').first);
    await tester.pumpAndSettle();
    await completeStartProfile(tester);
    expect(tester.takeException(), isNull);
    final created = repo.slots[1]!.state;
    expect(created.social.player.fullName, 'Deniz Yılmaz');
    expect(created.social.player.birthDate, '1992-03-15');
    expect(created.career.fullName, 'Deniz Yılmaz');

    // Telefon ana ekranı (açılış): yalnızca uygulamalar ve zaman widget'ı
    expect(find.text('Merhaba, Patron'), findsNothing);
    expect(find.text('Uygulamalar'), findsNothing);
    expect(find.byKey(const Key('phone_home_button')), findsOneWidget);
    expect(find.byKey(const Key('app_icon_whatsapp')), findsOneWidget);
    expect(find.byKey(const Key('app_icon_classifieds')), findsOneWidget);
    expect(find.byKey(const Key('dock_app_phone')), findsOneWidget);
    expect(find.byKey(const Key('dock_app_safari')), findsOneWidget);
    expect(find.byKey(const Key('time_widget')), findsOneWidget);
    expect(find.byKey(const Key('time_speed_button')), findsOneWidget);
    // Zaman widget'ında en yüksek hız x2'dir; x1 → x2 → x1 döngüsü vardır.
    expect(find.text('x1'), findsOneWidget);
    await tester.tap(find.byKey(const Key('time_speed_button')));
    await tester.pump();
    expect(find.text('x2'), findsOneWidget);
    await tester.tap(find.byKey(const Key('time_speed_button')));
    await tester.pump();
    expect(find.text('x1'), findsOneWidget);
    expect(find.text('x3'), findsNothing);
    expect(find.byKey(const Key('home_page_dot_1')), findsOneWidget);
    expect(repo.slots.length, 1);

    // Yaşam uygulaması: evde dinlen
    await openApp(tester, 'life');
    expect(find.text('Bugün'), findsOneWidget);
    expect(find.text('Kalan zaman'), findsOneWidget);
    expect(find.text('Yakınların'), findsOneWidget);
    expect(find.byKey(const Key('home_required_card')), findsOneWidget);
    expect(find.byKey(const Key('open_home_map_button')), findsOneWidget);
    await tester.tap(find.byKey(const Key('rest_at_home_button')));
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.social.player.timeSlotsLeft, 3);
    expect(repo.slots[1]!.state.social.player.energy, 96);
    await goHome(tester);

    // Şirketim uygulaması (Özet)
    await openApp(tester, 'company');
    expect(find.text('Şirket nabzı'), findsOneWidget);
    expect(find.text('Şirket değeri'), findsOneWidget);

    // Sıfır sermaye: önce kuruluş kredisi çekilir (Bankacılık → Kredi Al)
    expect(repo.slots[1]!.state.finance.loans, isEmpty);
    await openApp(tester, 'bank');
    await tester.tap(find.text('Kredi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kredi Al'));
    await tester.pumpAndSettle();
    expect(find.text('Kuruluş Kredisi'), findsOneWidget);
    await tester.ensureVisible(find.text('Krediyi Kullan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Krediyi Kullan'));
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.finance.loans.length, 1);
    expect(repo.slots[1]!.state.finance.accounts[Accounts.loanPrincipal], -10000000);
    expect(repo.slots[1]!.state.banking.hasAccount('bank_tarim'), isTrue);

    // Pazar uygulaması
    await openApp(tester, 'market');
    expect(find.text('Stok değeri'), findsOneWidget);
    await tester.tap(find.text('Hızlı Sipariş'));
    await tester.pumpAndSettle();
    expect(find.textContaining('sipariş oluşturuldu'), findsOneWidget);
    expect(repo.slots[1]!.state.orders, isNotEmpty);

    // Ürün kartı aç, fiyatını değiştir, kapat
    await tester.tap(find.text('Ekmek 250 g').first);
    await tester.pumpAndSettle();
    expect(find.text('Fırın tedariki'), findsOneWidget);
    expect(find.text('Mahalle Fırını'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '14,00');
    await tester.tap(find.text('Fiyatı Kaydet'));
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.products['p_ekmek']!.priceKurus, 1400);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('Tedarikçi teklifleri'), findsNothing);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    // Gece 00:00'a ulaşınca gün otomatik kapanır -> günlük rapor kartı
    await goHome(tester);
    await advanceOneDay(tester);
    expect(find.text('1 Ocak 2026 tamamlandı'), findsNothing);
    await drainDayDelivery(tester);
    expect(repo.slots[1]!.state.day, 1);
    expect(repo.slots[1]!.state.social.player.timeSlotsLeft, 4, reason: 'Yeni günde zaman blokları yenilenir');

    // Tarım Bankası uygulaması (PDF arayüzü): Özet, Kredi, Banka/POS
    await openApp(tester, 'bank');
    expect(find.text('Net varlık'), findsOneWidget);
    expect(find.text('Yaklaşan ödemeler'), findsOneWidget);
    expect(find.text('Kasa'), findsOneWidget);
    expect(find.text('Borç'), findsOneWidget);
    await tester.tap(find.text('Banka/POS'));
    await tester.pumpAndSettle();
    expect(find.text('Hesaplar'), findsOneWidget);
    expect(find.byKey(const Key('bank_iban_bank_tarim')), findsOneWidget);
    expect(find.byKey(const Key('bank_send_button_bank_tarim')), findsOneWidget);
    expect(find.text('Para Gönder'), findsOneWidget);
    await tester.tap(find.text('Kredi').first);
    await tester.pumpAndSettle();
    expect(find.text('Kredi notun'), findsOneWidget);
    expect(find.byKey(const Key('bank_loan_apply_button')), findsOneWidget);
    await tester.tap(find.text('Tablolar'));
    await tester.pumpAndSettle();
    expect(find.text('Gelir Tablosu'), findsOneWidget);
    expect(find.text('Bilanço'), findsOneWidget);
    await tester.tap(find.text('İşlemler'));
    await tester.pumpAndSettle();
    expect(find.text('Son İşlemler'), findsOneWidget);
    await tester.tap(find.text('Banka/POS'));
    await tester.pumpAndSettle();
    expect(find.text('Vadeli mevduat'), findsWidgets);
    expect(find.text('Para Yatır'), findsOneWidget, reason: 'Kuruluş kredisiyle vadesiz hesap zaten açıldı');

    // WhatsApp uygulaması: aile kategorisi, sohbet ve vakit geçirme
    await openApp(tester, 'whatsapp');
    expect(find.text('Tümü'), findsOneWidget);
    await tester.tap(find.text('Aile').first);
    await tester.pumpAndSettle();
    expect(find.text('Nermin Hanım'), findsOneWidget);
    await tester.tap(find.text('Nermin Hanım'));
    await tester.pumpAndSettle();
    // Güven/ilişki barları WhattApp'da görünmez; yalnızca Telefon uygulamasındadır.
    expect(find.text('Güven'), findsNothing);
    expect(find.text('İlişki'), findsNothing);
    await tester.tap(find.byKey(const Key('chat_option_hal')));
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.social.messages, isNotEmpty);
    expect(repo.slots[1]!.state.social.npcs['npc_anne']!.relationship, 82);
    await tester.tap(find.byKey(const Key('chat_spend_time_button')));
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.social.player.timeSlotsLeft, 3);
    expect(repo.slots[1]!.state.social.npcs['npc_anne']!.relationship, 87);
    await tester.tap(find.byKey(const Key('subpage_back')));
    await tester.pumpAndSettle();

    // Mail uygulaması: Bildirimler bölümü (eski Gelen Kutusu)
    await goHome(tester);
    await openApp(tester, 'mail');
    expect(find.text('Gelen Kutusu'), findsOneWidget);

    // Şirketim -> Modüller ızgarası ve alt ekranlar
    await openApp(tester, 'company');
    await tester.tap(find.text('Modüller').first);
    await tester.pumpAndSettle();
    expect(find.text('Modüller'), findsWidgets);
    expect(find.text('Şirketlerim'), findsOneWidget);

    await tester.tap(find.text('Şirketlerim'));
    await tester.pumpAndSettle();
    expect(find.text('Merkez Mağaza'), findsWidgets);
    await tester.tap(find.byKey(const Key('rename_store_button')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Yıldız Market');
    await tester.tap(find.text('Adı Kaydet'));
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.store.name, 'Yıldız Market');
    expect(find.text('Yıldız Market'), findsWidgets);
    await tester.tap(find.byKey(const Key('subpage_back')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Personel'));
    await tester.pumpAndSettle();
    expect(find.text('Ekip'), findsOneWidget);
    await tester.tap(find.text('Ayşe Kaya'));
    await tester.pumpAndSettle();
    expect(find.text('Maaş düzenle'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('Maaş düzenle'), findsNothing);

    // Personel artık telefondaki Çalışanlar uygulaması; Modüller'e dönüp devam et.
    await openApp(tester, 'company');
    await tester.tap(find.text('Raporlar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Hafta'), findsWidgets);

    // Raporlar Mail uygulamasında açılır; Şirketim → Modüller'den Binalar'a geç.
    await openApp(tester, 'company');
    await tester.tap(find.text('Binalar'));
    await tester.pumpAndSettle();
    expect(find.text('Büyüme planı'), findsOneWidget);
    expect(find.text('Depo'), findsWidgets);
    await tester.tap(find.byKey(const Key('subpage_back')));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('banka sohbeti güven ve hafızayı günceller; banka kategorisi açılır', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await tester.tap(find.text('Yeni Oyun').first);
    await tester.pumpAndSettle();
    await completeStartProfile(tester);

    await openApp(tester, 'whatsapp');
    await tester.tap(find.text('Banka').first);
    await tester.pumpAndSettle();
    expect(find.text('Tarım Bankası Temsilcisi'), findsOneWidget);
    await tester.tap(find.text('Tarım Bankası Temsilcisi'));
    await tester.pumpAndSettle();
    expect(find.text('Güven'), findsNothing);
    await tester.tap(find.byKey(const Key('chat_option_oranlar')));
    await tester.pumpAndSettle();
    final npc = repo.slots[1]!.state.social.npcs['npc_banka_tarim']!;
    expect(npc.trust, 56, reason: 'Varsayılan 55 güven +1');
    expect(npc.lastInteractionDay, 1);
    expect(repo.slots[1]!.state.social.messages.length, 2);
    expect(repo.slots[1]!.state.social.messages.last.text, contains('Tarım Bankası'));
    await tester.tap(find.byKey(const Key('subpage_back')));
    await tester.pumpAndSettle();
    expect(find.text('Tarım Bankası Temsilcisi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('kredi ve mevduat alt kartı açılır; mevcut kayıt ana menüden yüklenir', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await tester.tap(find.text('Yeni Oyun').first);
    await tester.pumpAndSettle();
    await completeStartProfile(tester);

    await openApp(tester, 'bank');
    await tester.tap(find.text('Kredi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kredi Al'));
    await tester.pumpAndSettle();
    expect(find.text('Kuruluş Kredisi'), findsOneWidget);
    expect(find.text('Krediyi Kullan'), findsOneWidget);
    await tester.ensureVisible(find.text('Krediyi Kullan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Krediyi Kullan'));
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.finance.loans.length, 1);
    expect(repo.slots[1]!.state.finance.accounts[Accounts.loanPrincipal], -10000000);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Banka/POS'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mevduat Aç'));
    await tester.pumpAndSettle();
    expect(find.text('Mevduatı Aç'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('Mevduatı Aç'), findsNothing);
    // İşlem bildirimlerinin (SnackBar) kapanmasını bekle; aksi halde alt kartları kapatabilir.
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();

    // Ayarlar uygulamasındaki Kayıtlar ekranından ana menüye dönüp kaydı yeniden yükle.
    await goHome(tester);
    await openApp(tester, 'settings');
    expect(find.text('Kayıtlar'), findsOneWidget);
    expect(find.textContaining('Deniz Yılmaz'), findsWidgets);
    await tester.ensureVisible(find.text('Ana Menüye Dön'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ana Menüye Dön'));
    await tester.pumpAndSettle();
    expect(find.text('Merhaba, Patron'), findsOneWidget);

    await tester.tap(find.text('Devam Et').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('time_widget')), findsOneWidget);
    await openApp(tester, 'company');
    expect(find.text('Şirket nabzı'), findsOneWidget);
    expect(repo.slots[1]!.state.finance.loans.length, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ürün siparişinde miktar klavyeyle girilir ve koli ile alınabilir', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await tester.tap(find.text('Yeni Oyun').first);
    await tester.pumpAndSettle();
    await completeStartProfile(tester);

    // Sipariş için kuruluş kredisi çek.
    await openApp(tester, 'bank');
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

    const offerId = 'ofg_anadolu_p_sut';
    final qtyField = find.byKey(const Key('offer_qty_field_$offerId'));
    final orderButton = find.byKey(const Key('offer_order_$offerId'));

    await openApp(tester, 'market');
    await tester.tap(find.text('Süt 1 L').first);
    await tester.pumpAndSettle();

    // 1) Klavyeyle adet gir: 35 adet
    await tester.ensureVisible(qtyField);
    await tester.pumpAndSettle();
    await tester.enterText(qtyField, '35');
    await tester.pumpAndSettle();
    expect(find.text('Toplam · 35 adet'), findsOneWidget);
    await tester.ensureVisible(orderButton);
    await tester.pumpAndSettle();
    await tester.tap(orderButton);
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.orders.last.quantity, 35);
    expect(repo.slots[1]!.state.orders.last.productId, 'p_sut');
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();

    // 2) Koli modu: Süt kolisi 12 adet. + ile 3 koli (36 adet), sonra klavyeyle 2 koli (24 adet)
    await tester.tap(find.text('Süt 1 L').first);
    await tester.pumpAndSettle();
    final caseChip = find.byKey(const Key('offer_case_$offerId'));
    await tester.ensureVisible(caseChip);
    await tester.pumpAndSettle();
    await tester.tap(caseChip);
    await tester.pumpAndSettle();
    expect(find.text('Toplam · 1 koli (12 adet)'), findsOneWidget);
    final incButton = find.byKey(const Key('offer_qty_inc_$offerId'));
    await tester.tap(incButton);
    await tester.pumpAndSettle();
    await tester.tap(incButton);
    await tester.pumpAndSettle();
    expect(find.text('Toplam · 3 koli (36 adet)'), findsOneWidget);
    await tester.enterText(qtyField, '2');
    await tester.pumpAndSettle();
    expect(find.text('Toplam · 2 koli (24 adet)'), findsOneWidget);
    await tester.ensureVisible(orderButton);
    await tester.pumpAndSettle();
    await tester.tap(orderButton);
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.orders.last.quantity, 24);
    expect(repo.slots[1]!.state.orders.length, 2);

    // Siparişler listesinde koli bilgisi görünür.
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Siparişler'));
    await tester.pumpAndSettle();
    expect(find.textContaining('24 adet (2 koli)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sözleşmeler ekranından dükkân kiralanır ve taşınılır', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await tester.tap(find.text('Yeni Oyun').first);
    await tester.pumpAndSettle();
    await completeStartProfile(tester);

    // Depozito ve fesih tazminatı için kuruluş kredisi çek.
    await openApp(tester, 'bank');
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

    // Sahibinden uygulaması (dükkân ilanları / sözleşmeler)
    await openApp(tester, 'classifieds');
    expect(find.text('İlanlar'), findsOneWidget);
    expect(find.text('Mevcut'), findsOneWidget);
    expect(find.textContaining('Devralınan Kira Sözleşmesi'), findsWidgets);

    final leaseButton = find.byKey(const Key('lease_property_prop_semt'));
    await tester.ensureVisible(leaseButton);
    await tester.pumpAndSettle();
    await tester.tap(leaseButton);
    await tester.pumpAndSettle();
    expect(find.textContaining('Kira Sözleşmesi · Sakin Sokak Şarküteri'), findsOneWidget);

    final signButton = find.byKey(const Key('lease_sign_button'));
    await tester.ensureVisible(signButton);
    await tester.pumpAndSettle();
    await tester.tap(signButton);
    await tester.pumpAndSettle();

    final s = repo.slots[1]!.state;
    expect(s.store.propertyId, 'prop_semt');
    expect(s.store.locationId, 'loc_semt');
    expect(s.store.capacityUnits, 800);
    expect(s.contracts.activeLease!.propertyId, 'prop_semt');
    expect(s.finance.accounts[Accounts.rentDeposit], 1950000);
    expect(s.finance.accounts[Accounts.contractPenalty], 3000000);
    expect(find.text('Sahibi.com'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('NPC kendiliğinden mesaj atar; sohbet açılınca okundu sayılır ve gündem görünür', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await tester.tap(find.text('Yeni Oyun').first);
    await tester.pumpAndSettle();
    await completeStartProfile(tester);

    // Üç gün ilerlet: aile üyeleri vakit istemek için kendiliğinden yazar.
    for (var day = 0; day < 3; day++) {
      await advanceOneDay(tester);
      // 3. günde gelen arama ekranı açılır; bu senaryoda reddedilir.
      final reject = find.byKey(const Key('incoming_call_reject'));
      if (reject.evaluate().isNotEmpty) {
        await tester.tap(reject);
        await tester.pumpAndSettle();
      }
    }
    final state = repo.slots[1]!.state;
    final incoming = state.social.messages.where((m) => m.npcId == 'npc_anne' && m.proactive && !m.read).toList();
    expect(incoming, isNotEmpty, reason: 'Nermin Hanım 3. günde kendiliğinden yazmalı');
    expect(state.social.unreadFor('npc_anne'), greaterThan(0));

    // Yeni gün bildirimlerinin tamamının gelip kapanmasını bekle.
    await drainDayDelivery(tester);
    await openApp(tester, 'whatsapp');
    // WhattApp yalnızca Sohbetler, Aramalar ve Kişiler sekmelerini içerir.
    expect(find.byKey(const Key('whatsapp_tab_0')), findsOneWidget);
    expect(find.byKey(const Key('whatsapp_tab_2')), findsOneWidget);
    expect(find.byKey(const Key('whatsapp_tab_3')), findsNothing);
    expect(find.text('Bildirimler'), findsNothing);
    expect(find.textContaining('yeni'), findsWidgets);
    await tester.tap(find.text('Aile').first);
    await tester.pumpAndSettle();
    expect(find.text('Nermin Hanım'), findsOneWidget);
    await tester.tap(find.text('Nermin Hanım'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Gündem:'), findsOneWidget);
    expect(find.text(incoming.first.text), findsOneWidget);
    expect(repo.slots[1]!.state.social.unreadFor('npc_anne'), 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('banka sohbetine yazılan mesajla para çekilir', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await tester.tap(find.text('Yeni Oyun').first);
    await tester.pumpAndSettle();
    await completeStartProfile(tester);

    await openApp(tester, 'bank');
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
    expect(repo.slots[1]!.state.banking.demandOf('bank_tarim'), 10000000);

    await openApp(tester, 'whatsapp');
    await tester.tap(find.text('Banka').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tarım Bankası Temsilcisi'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Gündem:'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('chat_message_field')), '5.000 TL çek');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('chat_send_button')));
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.banking.demandOf('bank_tarim'), 9500000);
    expect(find.textContaining('serbest nakde çekildi'), findsOneWidget);
    expect(find.text('5.000 TL çek'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('telefon ana ekranı, uygulama geçişleri, e-Devlet ve Mail çalışır', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await tester.tap(find.text('Yeni Oyun').first);
    await tester.pumpAndSettle();
    await completeStartProfile(tester);

    // Tarım Bankası uygulaması ana ekrandaki ikondan açılır.
    await openApp(tester, 'bank');
    expect(find.text('Net varlık'), findsOneWidget);
    expect(find.text('Yaklaşan ödemeler'), findsOneWidget);

    // Ana ekran düğmesi telefon ana ekranına döndürür.
    await goHome(tester);
    expect(find.byKey(const Key('time_widget')), findsOneWidget);

    // e-Devlet uygulaması: şirket kaydı, tapu/mülk ve sözleşme bağlantısı.
    await openApp(tester, 'edevlet');
    expect(find.text('e-Devlet'), findsWidgets);
    expect(find.text('Şirket kaydı'), findsOneWidget);
    expect(find.text('Tapu ve mülk durumu'), findsOneWidget);
    expect(find.text('Yeni İşletme'), findsOneWidget);
    final contractsButton = find.byKey(const Key('edevlet_contracts_button'));
    await tester.ensureVisible(contractsButton);
    await tester.pumpAndSettle();
    await tester.tap(contractsButton);
    await tester.pumpAndSettle();
    expect(find.text('İlanlar'), findsOneWidget);

    // Dock üzerinden Pazar'a, ardından Mail uygulamasına geçilir.
    await openApp(tester, 'market');
    expect(find.text('Stok değeri'), findsOneWidget);
    await openApp(tester, 'mail');
    expect(find.text('Gelen Kutusu'), findsOneWidget);
    expect(find.text('Raporlar'), findsNothing, reason: 'Mail yalnızca gelen kutusudur');

    // Raporlar Şirketim uygulamasının Modüller bölümünde açılır.
    await openApp(tester, 'company');
    await tester.tap(find.text('Modüller').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Raporlar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Hafta'), findsWidgets);

    // Ayarlar uygulaması kayıt ekranını gösterir.
    await goHome(tester);
    await openApp(tester, 'settings');
    expect(find.text('Kayıtlar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('iflas eden kayıtta ana ekran uyarı verir ve gün ilerletilemez', (tester) async {
    final repo = MemoryGameRepository();
    final content = loadTestContent();
    final bankrupt = runDays(content, newTestGame(content), 14).state;
    expect(bankrupt.finance.bankrupt, isTrue);
    await repo.createSlot(slotId: 1, name: 'İflas Kaydı', initialState: bankrupt);
    await pumpApp(tester, repo);
    await tester.tap(find.text('Devam Et').first);
    await tester.pumpAndSettle();

    expect(find.text('İşletme iflas etti'), findsOneWidget);
    expect(find.textContaining('yeni bir oyun başlatabilirsin'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byKey(const Key('time_speed_button')));
      await tester.pump();
    }
    await tester.pump(const Duration(seconds: 25));
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.day, 14, reason: 'İflas eden kayıtta gün ilerlemez');
    expect(find.textContaining('İşletme iflas etti'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Sahibinden: favori, filtre, ilan detayı ve mülk sahibiyle WhatsApp pazarlığı', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await tester.tap(find.text('Yeni Oyun').first);
    await tester.pumpAndSettle();
    await completeStartProfile(tester);

    await openApp(tester, 'classifieds');
    expect(find.text('İlanlar'), findsOneWidget);

    // Favorilere ekle ve Favoriler filtresinde yalnızca o ilanı gör.
    final favButton = find.byKey(const Key('favorite_property_prop_semt'));
    await tester.ensureVisible(favButton);
    await tester.pumpAndSettle();
    await tester.tap(favButton);
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.contracts.favorites, contains('prop_semt'));

    await tester.ensureVisible(find.text('Favoriler'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Favoriler'));
    await tester.pumpAndSettle();
    expect(find.text('Sakin Sokak Şarküteri'), findsOneWidget);
    expect(find.text('Rüzgâr Kahve & Fırın'), findsNothing);

    // İlan detayına gir ve mülk sahibiyle pazarlık sohbetini aç.
    await tester.ensureVisible(find.text('Sakin Sokak Şarküteri'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sakin Sokak Şarküteri'));
    await tester.pumpAndSettle();
    expect(find.text('Nuri Bey ile Pazarlık Et'), findsOneWidget);
    final chatButton = find.byKey(const Key('detail_chat_landlord_prop_semt'));
    await tester.ensureVisible(chatButton);
    await tester.pumpAndSettle();
    await tester.tap(chatButton);
    await tester.pumpAndSettle();
    expect(find.textContaining('Gündem:'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('chat_message_field')), 'kirayı 19.200 TL yapalım');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('chat_send_button')));
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.contracts.negotiatedRents['prop_semt'], 1920000);
    expect(find.textContaining('Anlaştık'), findsOneWidget);

    // Sohbet WhattApp içinde açıldı; geri dönünce WhattApp sohbet listesi gelir.
    await tester.tap(find.byKey(const Key('subpage_back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('whatsapp_tab_0')), findsOneWidget);

    // Ana ekrana dönüp Sahibi.com ilanına tekrar gir: pazarlık etiketi görünür.
    await goHome(tester);
    await openApp(tester, 'classifieds');
    await tester.tap(find.text('Favoriler'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Pazarlık yapıldı'));
    await tester.pumpAndSettle();
    expect(find.text('Pazarlık yapıldı'), findsOneWidget);

    // Satılık filtresinde yalnızca satılık ilanlar listelenir.
    await tester.ensureVisible(find.text('Satılık'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Satılık'));
    await tester.pumpAndSettle();
    expect(find.text('Nar Market Merkez'), findsWidgets);
    expect(find.text('Sakin Sokak Şarküteri'), findsNothing);
    expect(find.text('Rüzgâr Kahve & Fırın'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('yeni oyun başlarken ad soyad ve doğum tarihi sorulur; bilgiler sonradan değiştirilemez', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);

    await tester.tap(find.text('Yeni Oyun').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('start_first_name')), findsOneWidget);
    expect(find.byKey(const Key('start_last_name')), findsOneWidget);
    expect(find.byKey(const Key('start_birth_date')), findsOneWidget);

    // Boş form gönderilemez.
    await tester.tap(find.byKey(const Key('start_submit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('start_profile_error')), findsOneWidget);
    expect(repo.slots, isEmpty);

    // 18 yaşından küçükler reddedilir.
    await tester.enterText(find.byKey(const Key('start_first_name')), 'Deniz');
    await tester.enterText(find.byKey(const Key('start_last_name')), 'Yılmaz');
    await tester.enterText(find.byKey(const Key('start_birth_date')), '01.01.2015');
    await tester.tap(find.byKey(const Key('start_submit')));
    await tester.pumpAndSettle();
    expect(find.textContaining('18 yaşında'), findsOneWidget);
    expect(repo.slots, isEmpty);

    await tester.enterText(find.byKey(const Key('start_birth_date')), '15.03.1992');
    await tester.tap(find.byKey(const Key('start_submit')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(repo.slots.length, 1);
    final created = repo.slots[1]!;
    expect(created.name, 'Deniz Yılmaz');
    expect(created.state.social.player.firstName, 'Deniz');
    expect(created.state.social.player.lastName, 'Yılmaz');
    expect(created.state.social.player.birthDate, '1992-03-15');
    expect(created.state.career.fullName, 'Deniz Yılmaz');

    // NetWork. profilinde doğum tarihi görünür, ad soyad kilitlidir.
    await openApp(tester, 'network');
    await tester.tap(find.byKey(const Key('network_tab_2')));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const Key('network_profile_display_name'))).data, 'Deniz Yılmaz');
    expect(tester.widget<Text>(find.byKey(const Key('network_profile_birth'))).data, contains('15 Mart 1992'));
    await tester.tap(find.byKey(const Key('network_edit_profile')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('network_profile_name_locked')), findsOneWidget);
    expect(find.byKey(const Key('network_profile_name')), findsNothing);
    await tester.enterText(find.byKey(const Key('network_profile_headline')), 'Satış danışmanı');
    await tester.tap(find.byKey(const Key('network_profile_save')));
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.career.fullName, 'Deniz Yılmaz');
    expect(repo.slots[1]!.state.career.headline, 'Satış danışmanı');
    expect(repo.slots[1]!.state.social.player.fullName, 'Deniz Yılmaz');
    expect(repo.slots[1]!.state.social.player.birthDate, '1992-03-15');
    expect(tester.takeException(), isNull);
  });

  testWidgets('İstanbulkart: bakiye yükle, abonman al ve seçilen yere git; TaksiGO daha hızlı ama pahalı', (tester) async {
    final content = loadTestContent();
    final initial = fundedTestGame(content, seed: 42);
    final repo = MemoryGameRepository();
    await repo.createSlot(slotId: 1, name: 'Ulaşım', initialState: initial);
    await pumpApp(tester, repo);
    await tester.tap(find.text('Devam Et').first);
    await tester.pumpAndSettle();

    // İstanbulkart: bakiye yükleme ve abonman.
    await openApp(tester, 'istanbulkart');
    expect(find.byKey(const Key('istanbulkart_balance')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('istanbulkart_abonman_status'))).data, 'Abonman yok');
    await tester.tap(find.byKey(const Key('istanbulkart_topup_100')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('purchase_sheet')), findsOneWidget);
    await tester.tap(find.byKey(const Key('purchase_option_cash')));
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.worldMap.istanbulKartKurus, 10000);

    final abonman = find.byKey(const Key('istanbulkart_abonman_buy'));
    await tester.ensureVisible(abonman);
    await tester.pumpAndSettle();
    await tester.tap(abonman);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('purchase_sheet')), findsOneWidget);
    await tester.tap(find.byKey(const Key('purchase_option_cash')));
    await tester.pumpAndSettle();
    final afterAbonman = repo.slots[1]!.state;
    expect(afterAbonman.worldMap.hasAbonmanOn(afterAbonman.currentDayNumber), isTrue);
    expect(tester.widget<Text>(find.byKey(const Key('istanbulkart_abonman_status'))).data, contains('Abonman'));

    // Hedef seç ve abonmanla ücretsiz yola çık.
    final dest = find.byKey(const Key('istanbulkart_dest_poi_kadikoy_iskele'));
    await tester.ensureVisible(dest);
    await tester.pumpAndSettle();
    await tester.tap(dest);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const Key('istanbulkart_quote'))).data, contains('Abonman'));
    final balanceBefore = repo.slots[1]!.state.worldMap.istanbulKartKurus;
    await tester.tap(find.byKey(const Key('istanbulkart_go_button')));
    await tester.pumpAndSettle();
    var ride = repo.slots[1]!.state;
    expect(ride.time.activeActionId, startsWith('travel:transit:poi_kadikoy_iskele'));
    expect(ride.worldMap.activeRoute?.mode, 'transit');
    expect(ride.worldMap.istanbulKartKurus, balanceBefore);

    // Yolculuk tamamlanınca ana ekrana dön ve TaksiGO'yu aç.
    await tester.pump(const Duration(seconds: 80));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('phone_home_button')));
    await tester.pumpAndSettle();
    await openApp(tester, 'taksigo');
    expect(find.text('TaksiGO'), findsWidgets);
    final taksiDest = find.byKey(const Key('taksigo_dest_poi_kozyatagi'));
    await tester.ensureVisible(taksiDest);
    await tester.pumpAndSettle();
    await tester.tap(taksiDest);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const Key('taksigo_quote'))).data, contains('Taksi ile'));
    expect(tester.widget<Text>(find.byKey(const Key('taksigo_compare'))).data, contains('Toplu taşıma'));

    final cashBefore = repo.slots[1]!.state.finance.accounts[Accounts.cash]!;
    await tester.tap(find.byKey(const Key('taksigo_go_button')));
    await tester.pumpAndSettle();
    ride = repo.slots[1]!.state;
    expect(ride.time.activeActionId, startsWith('travel:taxi:poi_kozyatagi'));
    expect(ride.worldMap.activeRoute?.mode, 'taxi');
    expect(ride.finance.accounts[Accounts.cash], lessThan(cashBefore));
    expect(tester.takeException(), isNull);
  });

  testWidgets('kart bilgileri kopyalanır; İstanbulkart yükleme ve abonman kartla ödenir', (tester) async {
    final content = loadTestContent();
    var initial = fundedTestGame(content, seed: 42);
    initial = BankingCommands.openDemandAccount(base: initial, content: content, bankId: 'bank_tarim').state;
    initial = BankingCommands.depositToDemand(base: initial, content: content, bankId: 'bank_tarim', amountKurus: 5000000).state;
    initial = CardCommands.applyDebitCard(base: initial, content: content, bankId: 'bank_tarim').state;
    initial = CardCommands.applyCreditCard(base: initial, content: content, bankId: 'bank_tarim').state;
    final debit = initial.banking.cards.firstWhere((c) => c.isDebit);
    final credit = initial.banking.cards.firstWhere((c) => c.isCredit);
    final repo = MemoryGameRepository();
    await repo.createSlot(slotId: 1, name: 'Kart', initialState: initial);

    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        final args = Map<String, dynamic>.from(call.arguments as Map);
        copied.add(args['text'] as String);
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

    await pumpApp(tester, repo);
    await tester.tap(find.text('Devam Et').first);
    await tester.pumpAndSettle();

    // Banka Kartlar sekmesinde tek dokunuşla kart numarası ve tüm kart bilgileri kopyalanır.
    await openApp(tester, 'bank');
    await tester.tap(find.text('Kartlar'));
    await tester.pumpAndSettle();
    final copyNumber = find.byKey(Key('card_copy_number_${debit.id}'));
    await tester.ensureVisible(copyNumber);
    await tester.pumpAndSettle();
    await tester.tap(copyNumber);
    await tester.pumpAndSettle();
    expect(copied.last, debit.formattedNumber);

    final copyInfo = find.byKey(Key('card_copy_${debit.id}'));
    await tester.ensureVisible(copyInfo);
    await tester.pumpAndSettle();
    await tester.tap(copyInfo);
    await tester.pumpAndSettle();
    expect(copied.last, contains(debit.formattedNumber));
    expect(copied.last, contains(debit.expiryLabel));
    expect(copied.last, contains(debit.cvv));
    expect(copied.last, contains('Tarım Bankası'));

    final copyCredit = find.byKey(Key('card_copy_${credit.id}'));
    await tester.ensureVisible(copyCredit);
    await tester.pumpAndSettle();
    await tester.tap(copyCredit);
    await tester.pumpAndSettle();
    expect(copied.last, contains(credit.formattedNumber));
    expect(copied.last, contains('Kredi Kartı'));

    // İstanbulkart yükleme: banka kartı seçilince vadesiz hesaptan düşer.
    await tester.tap(find.byKey(const Key('phone_home_button')));
    await tester.pumpAndSettle();
    await openApp(tester, 'istanbulkart');
    final demandBefore = repo.slots[1]!.state.banking.demandOf('bank_tarim');
    final cashBefore = repo.slots[1]!.state.finance.accounts[Accounts.cash]!;
    await tester.tap(find.byKey(const Key('istanbulkart_topup_50')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('purchase_sheet')), findsOneWidget);
    expect(find.byKey(Key('purchase_option_card_${debit.id}')), findsOneWidget);
    expect(find.byKey(Key('purchase_option_card_${credit.id}')), findsOneWidget);
    await tester.tap(find.byKey(Key('purchase_option_card_${debit.id}')));
    await tester.pumpAndSettle();
    var after = repo.slots[1]!.state;
    expect(after.worldMap.istanbulKartKurus, 5000);
    expect(after.banking.demandOf('bank_tarim'), demandBefore - 5000);
    expect(after.finance.accounts[Accounts.cash], cashBefore - 5000);

    // Abonman: kredi kartıyla ödenince borç ve limit güncellenir, nakit değişmez.
    final abonman = find.byKey(const Key('istanbulkart_abonman_buy'));
    await tester.ensureVisible(abonman);
    await tester.pumpAndSettle();
    await tester.tap(abonman);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('purchase_option_card_${credit.id}')));
    await tester.pumpAndSettle();
    after = repo.slots[1]!.state;
    expect(after.worldMap.hasAbonmanOn(after.currentDayNumber), isTrue);
    final usedCredit = after.banking.cards.firstWhere((c) => c.id == credit.id);
    expect(usedCredit.debtKurus, MapTravelMath.abonmanPriceKurus);
    expect(usedCredit.availableLimitKurus, credit.availableLimitKurus - MapTravelMath.abonmanPriceKurus);
    expect(after.banking.demandOf('bank_tarim'), demandBefore - 5000);
    expect(tester.takeException(), isNull);
  });

  testWidgets('harita navigasyonu hedefe akıcı ulaşır; Vardın kartı onay bekler', (tester) async {
    final content = loadTestContent();
    var initial = NewGameFactory.create(content: content, seed: 42, individualStart: true, legacyAllApps: false);
    initial = OsCommands.installApp(base: initial, content: content, appId: 'harita').state;
    final repo = MemoryGameRepository(legacyHome: false);
    await repo.createSlot(slotId: 1, name: 'Harita', initialState: initial);
    await pumpApp(tester, repo);
    await tester.tap(find.text('Devam Et').first);
    await tester.pumpAndSettle();

    final icon = find.byKey(const Key('app_icon_harita'));
    for (var page = 0; page < 2 && icon.evaluate().isEmpty; page++) {
      final dot = find.byKey(Key('home_page_dot_$page'));
      if (dot.evaluate().isNotEmpty) {
        await tester.tap(dot);
        await tester.pumpAndSettle();
      }
    }
    await tester.ensureVisible(icon);
    await tester.pumpAndSettle();
    await tester.tap(icon);
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2500)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('harita_map')), findsOneWidget);

    final scrollable = find.descendant(of: find.byKey(const Key('map_places_menu')), matching: find.byType(Scrollable));
    final place = find.byKey(const Key('map_place_property_prop_merkez'));
    await tester.scrollUntilVisible(place, 60, scrollable: scrollable);
    await tester.pumpAndSettle();
    await tester.tap(place);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('map_route_card')), findsOneWidget);

    await tester.tap(find.byKey(const Key('map_travel_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final container = ProviderScope.containerOf(tester.element(find.byType(IsletmeApp)));
    final started = container.read(gameSessionProvider).value!.state;
    expect(started.time.activeActionId, startsWith('travel:walk:property_prop_merkez'));
    expect(started.worldMap.lat, MapCommands.storeLat);
    expect(started.time.actionRemainingGameSeconds, greaterThanOrEqualTo(4 * 60));

    // Yolculuk bitene kadar birer saniyelik adımlarla ilerle.
    for (var i = 0; i < 90; i++) {
      await tester.pump(const Duration(seconds: 1));
      final current = container.read(gameSessionProvider).value!.state;
      if (!current.time.isAction) break;
    }
    await tester.pumpAndSettle();
    final arrived = container.read(gameSessionProvider).value!.state;
    expect(arrived.time.isAction, isFalse);
    expect(arrived.worldMap.currentPoiId, 'property_prop_merkez');
    expect(arrived.phone.notifications.any((n) => n.title == 'Vardın'), isTrue);
    expect(find.byKey(const Key('map_arrived_card')), findsOneWidget);
    expect(find.textContaining('hedefine ulaştın'), findsOneWidget);

    await tester.tap(find.byKey(const Key('map_arrived_ok')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('map_arrived_card')), findsNothing);
    expect(find.byKey(const Key('map_route_card')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('zaman widgetındaki Günü Tamamla düğmesi günü bitirir ve sonraki güne geçirir', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await tester.tap(find.text('Yeni Oyun').first);
    await tester.pumpAndSettle();
    await completeStartProfile(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(IsletmeApp)));
    expect(container.read(gameSessionProvider).value!.state.day, 0);
    final button = find.byKey(const Key('time_complete_day_button'));
    expect(button, findsOneWidget);
    expect(find.text('Günü Tamamla'), findsOneWidget);

    await tester.tap(button);
    await tester.pumpAndSettle();
    final after = container.read(gameSessionProvider).value!.state;
    expect(after.day, 1);
    expect(after.time.dayIndex, 1);
    expect(after.reports, isNotEmpty);
    await drainDayDelivery(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Telefonda tanışılan evren NPC’si rehberde ve WhattApp’ta görünür; ondan önce mesaj atılamaz', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await tester.tap(find.text('Yeni Oyun').first);
    await tester.pumpAndSettle();
    await completeStartProfile(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(IsletmeApp)));
    final session = container.read(gameSessionProvider).value!;
    final stranger = SocialOps.strangers(session.content, session.state).first;
    expect(container.read(gameSessionProvider).value!.state.social.npcs.containsKey(stranger.id), isFalse);

    await tester.tap(find.byKey(const Key('dock_app_phone')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('phone_tab_contacts')));
    await tester.pumpAndSettle();
    expect(find.byKey(Key('contact_${stranger.id}')), findsNothing);

    await tester.tap(find.byKey(const Key('phone_meet_people_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('meet_people_sheet')), findsOneWidget);
    expect(find.textContaining(stranger.phone), findsWidgets);
    await tester.tap(find.byKey(Key('meet_npc_${stranger.id}')));
    await tester.pumpAndSettle();
    expect(container.read(gameSessionProvider).value!.state.social.npcs.containsKey(stranger.id), isTrue);

    await tester.tapAt(const Offset(195, 24));
    await tester.pumpAndSettle();
    final contact = find.byKey(Key('contact_${stranger.id}'));
    await tester.scrollUntilVisible(
      contact,
      120,
      scrollable: find.descendant(of: find.byKey(const Key('phone_contacts_list')), matching: find.byType(Scrollable)),
    );
    await tester.pumpAndSettle();
    expect(contact, findsOneWidget);
    await tester.tap(contact);
    await tester.pumpAndSettle();
    expect(find.text(stranger.name), findsWidgets);
    await tester.tap(find.byKey(Key('whatsapp_from_contact_${stranger.id}')));
    await tester.pumpAndSettle();
    expect(find.text(stranger.name), findsWidgets);
    expect(find.byKey(const Key('chat_option_hal')), findsOneWidget);
    await tester.tap(find.byKey(const Key('chat_option_hal')));
    await tester.pumpAndSettle();
    expect(container.read(gameSessionProvider).value!.state.social.messages.any((m) => m.npcId == stranger.id), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('bankada kredi çekilince vadesiz hesap bakiyesi ekranda anında güncellenir', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await tester.tap(find.text('Yeni Oyun').first);
    await tester.pumpAndSettle();
    await completeStartProfile(tester);

    await openApp(tester, 'bank');
    await tester.tap(find.text('Kredi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kredi Al'));
    await tester.pumpAndSettle();
    expect(find.text('Kuruluş Kredisi'), findsOneWidget);
    await tester.ensureVisible(find.text('Krediyi Kullan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Krediyi Kullan'));
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.banking.demandOf('bank_tarim'), 10000000);

    // Sheet kapandıktan sonra ekran yeniden açılmadan bakiye görünmeli.
    await tester.tap(find.text('Özet'));
    await tester.pumpAndSettle();
    final balance = find.byKey(const Key('tarim_demand_balance'));
    expect(balance, findsOneWidget);
    expect(tester.widget<Text>(balance).data, '100.000 TL');
    // Vadesiz hesaptaki kredi tutarı varlıklar içinde görünür; net varlık borç düşülerek 0'dır.
    expect(tester.widget<Text>(find.byKey(const Key('tarim_net_assets'))).data, '0 TL');
    expect(
      tester.widget<Text>(find.byKey(const Key('tarim_net_assets_breakdown'))).data,
      'Varlıklar 100.000 TL · Borçlar 100.000 TL',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('İşe Git haritayı açar, ulaşım türü seçilir; erken varınca Vardiyaya Bekle vardiyayı otomatik başlatır', (tester) async {
    final content = loadTestContent();
    final job = content.job('job_market_cashier');
    final initial = fundedTestGame(content, seed: 42);
    initial.career.employedJobId = job.id;
    initial.career.employedSinceDay = 1;
    initial.career.salaryBankId = 'bank_tarim';
    initial.banking.demandBalances['bank_tarim'] = 0;
    initial.time.absoluteGameMinutes = job.workStartMinute - 30;
    final repo = MemoryGameRepository();
    await repo.createSlot(slotId: 1, name: 'İşe Gidiş', initialState: initial);
    await pumpApp(tester, repo);
    await tester.tap(find.text('Devam Et').first);
    await tester.pumpAndSettle();

    // İşe Git: harita iş yeri hedefiyle açılır ve ulaşım türü seçtirir.
    await openApp(tester, 'isim');
    final go = find.byKey(const Key('myjob_go_to_work'));
    await tester.scrollUntilVisible(go, 180, scrollable: find.descendant(of: find.byKey(const Key('myjob_list')), matching: find.byType(Scrollable)));
    await tester.pumpAndSettle();
    await tester.tap(go);
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2500)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('harita_map')), findsOneWidget);
    expect(find.byKey(const Key('map_route_card')), findsOneWidget);
    expect(find.byKey(const Key('map_mode_walk')), findsOneWidget);
    expect(find.byKey(const Key('map_mode_transit')), findsOneWidget);
    expect(find.byKey(const Key('map_mode_taxi')), findsOneWidget);
    expect(find.textContaining(job.workplaceName), findsWidgets);
    await tester.tap(find.byKey(const Key('map_mode_taxi')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('map_travel_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      ProviderScope.containerOf(tester.element(find.byType(IsletmeApp))).read(gameSessionProvider).value!.state.time.activeActionId,
      startsWith('travel:taxi:workplace_${job.id}'),
    );
    // Testi temiz kapatmak için eylem durumunu temizle.
    await tester.tap(find.byKey(const Key('phone_home_button')));
    await tester.pumpAndSettle();

  });

  testWidgets('İşim: erken varınca Vardiyaya Bekle vardiyayı otomatik başlatır', (tester) async {
    final content = loadTestContent();
    final job = content.job('job_market_cashier');

    // Erken varış: Vardiyaya Bekle butonu vardiyayı başlangıç saatinde otomatik açar.
    final early = fundedTestGame(content, seed: 42);
    early.career.employedJobId = job.id;
    early.career.employedSinceDay = 1;
    early.career.salaryBankId = 'bank_tarim';
    early.banking.demandBalances['bank_tarim'] = 0;
    early.worldMap.lat = job.workplaceLat;
    early.worldMap.lon = job.workplaceLon;
    early.time.absoluteGameMinutes = job.workStartMinute - 30;
    final repo2 = MemoryGameRepository();
    await repo2.createSlot(slotId: 1, name: 'Bekleme', initialState: early);
    await pumpApp(tester, repo2);
    await tester.tap(find.text('Devam Et').first);
    await tester.pumpAndSettle();
    await openApp(tester, 'isim');
    final wait = find.byKey(const Key('myjob_wait_shift'));
    await tester.scrollUntilVisible(wait, 180, scrollable: find.descendant(of: find.byKey(const Key('myjob_list')), matching: find.byType(Scrollable)));
    await tester.pumpAndSettle();
    expect(tester.widget<ButtonStyleButton>(wait).onPressed, isNotNull);
    final work = find.byKey(const Key('myjob_work_shift'));
    expect(tester.widget<ButtonStyleButton>(work).onPressed, isNull);
    await tester.tap(wait);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final container2 = ProviderScope.containerOf(tester.element(find.byType(IsletmeApp)));
    expect(container2.read(gameSessionProvider).value!.state.time.activeActionId, anyOf('wait_shift', 'work_shift'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 150));
    final after = container2.read(gameSessionProvider).value!.state;
    expect(after.time.minuteOfDay, job.workStartMinute);
    expect(after.time.activeActionId, 'work_shift');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Harita: 3B takip görünümü seçilebilir; perspektif açılıp kapanır ve kontroller çalışır', (tester) async {
    final content = loadTestContent();
    var initial = NewGameFactory.create(content: content, seed: 42, individualStart: true, legacyAllApps: false);
    initial = OsCommands.installApp(base: initial, content: content, appId: 'harita').state;
    final repo = MemoryGameRepository(legacyHome: false);
    await repo.createSlot(slotId: 1, name: 'Harita 3B', initialState: initial);
    await pumpApp(tester, repo);
    await tester.tap(find.text('Devam Et').first);
    await tester.pumpAndSettle();

    final icon = find.byKey(const Key('app_icon_harita'));
    for (var page = 0; page < 2 && icon.evaluate().isEmpty; page++) {
      final dot = find.byKey(Key('home_page_dot_$page'));
      if (dot.evaluate().isNotEmpty) {
        await tester.tap(dot);
        await tester.pumpAndSettle();
      }
    }
    await tester.ensureVisible(icon);
    await tester.pumpAndSettle();
    await tester.tap(icon);
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2500)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('harita_map')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('map_tilt_label'))).data, '2B Görünüm');

    Finder perspectiveTransforms() => find.descendant(
          of: find.byKey(const Key('harita_map')),
          matching: find.byWidgetPredicate((w) => w is Transform && w.transform.entry(3, 2).abs() > 0.0001),
        );
    expect(perspectiveTransforms(), findsNothing);

    // 3B takip görünümüne geç: perspektif eğimi uygulanır.
    await tester.tap(find.byKey(const Key('map_tilt_chip')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.widget<Text>(find.byKey(const Key('map_tilt_label'))).data, '3B Takip');
    expect(perspectiveTransforms(), findsOneWidget);

    // 3B görünümde kontroller ve dokunma dönüşümleri bozulmaz.
    await tester.tap(find.byKey(const Key('map_locate')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('map_zoom_in')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('map_rotate')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Tekrar 2B görünüme dön.
    await tester.tap(find.byKey(const Key('map_tilt')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.widget<Text>(find.byKey(const Key('map_tilt_label'))).data, '2B Görünüm');
    expect(perspectiveTransforms(), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Bildirim balonu: 5 sn görünür, dokununca açılır, yukarı itilince kapanır, Material atası vardır', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await tester.tap(find.text('Yeni Oyun').first);
    await tester.pumpAndSettle();
    await completeStartProfile(tester);

    final ctx = tester.element(find.byKey(const Key('time_widget')));
    var tapped = false;
    void show({VoidCallback? onTap}) => showOsBanner(
          ctx,
          icon: Icons.chat_bubble_rounded,
          foreground: const Color(0xFF159A57),
          background: const Color(0xFFDDF6E8),
          title: 'Nermin Hanım',
          body: 'Bu hafta sonu bir kahve içelim mi? Uzun zamandır görüşemedik.',
          onTap: onTap,
        );

    show(onTap: () => tapped = true);
    await tester.pump();
    expect(find.byKey(const Key('os_banner')), findsOneWidget);
    // Kök Overlay'de metnin sarı alt çizgiyle çizilmemesi için Material atası olmalı.
    expect(
      find.ancestor(of: find.byKey(const Key('os_banner')), matching: find.byType(Material)),
      findsWidgets,
    );
    await tester.pump(const Duration(seconds: 3));
    expect(find.byKey(const Key('os_banner')), findsOneWidget, reason: 'Balon 3. saniyede hâlâ görünür olmalı');
    await tester.tap(find.byKey(const Key('os_banner')));
    await tester.pumpAndSettle();
    expect(tapped, isTrue);
    expect(find.byKey(const Key('os_banner')), findsNothing);

    // Yukarı itince hemen kapanır.
    show();
    await tester.pump();
    expect(find.byKey(const Key('os_banner')), findsOneWidget);
    await tester.drag(find.byKey(const Key('os_banner')), const Offset(0, -90));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('os_banner')), findsNothing);

    // Kendiliğinden kapanma süresi 5 saniyedir.
    show();
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    expect(find.byKey(const Key('os_banner')), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('os_banner')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('WhattApp sohbet listesi okunmamış ve yeni mesajı en üste alır', (tester) async {
    final content = loadTestContent();
    final initial = fundedTestGame(content, seed: 42);
    final day = initial.currentDayNumber;
    initial.social.messages
      ..add(ChatMessage(id: 'm_eski', npcId: 'npc_anne', fromPlayer: false, text: 'Eski mesaj', day: day, read: true, proactive: true))
      ..add(ChatMessage(id: 'm_yeni', npcId: 'npc_musteri_mehmet', fromPlayer: false, text: 'Yeni mesaj', day: day, read: false, proactive: true));
    final repo = MemoryGameRepository();
    await repo.createSlot(slotId: 1, name: 'Sohbet Sırası', initialState: initial);
    await pumpApp(tester, repo);
    await tester.tap(find.text('Devam Et').first);
    await tester.pumpAndSettle();
    await openApp(tester, 'whatsapp');
    final mehmet = find.byKey(const Key('chat_row_npc_musteri_mehmet'));
    final anne = find.byKey(const Key('chat_row_npc_anne'));
    expect(mehmet, findsOneWidget);
    expect(anne, findsOneWidget);
    expect(tester.getTopLeft(mehmet).dy, lessThan(tester.getTopLeft(anne).dy));
    expect(find.text('Yeni mesaj'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('WhattApp mesaj balonuna basınca doğrudan o sohbet açılır', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await tester.tap(find.text('Yeni Oyun').first);
    await tester.pumpAndSettle();
    await completeStartProfile(tester);

    for (var day = 0; day < 3; day++) {
      await advanceOneDay(tester);
      final reject = find.byKey(const Key('incoming_call_reject'));
      if (reject.evaluate().isNotEmpty) {
        await tester.tap(reject);
        await tester.pumpAndSettle();
      }
    }
    final incoming = repo.slots[1]!.state.social.messages
        .firstWhere((m) => m.npcId == 'npc_anne' && m.proactive && !m.read);
    var found = false;
    for (var second = 0; second < 120 && !found; second++) {
      await tester.pump(const Duration(seconds: 1));
      final banner = find.byKey(const Key('os_banner'));
      if (banner.evaluate().isEmpty) continue;
      final hasTitle = find.descendant(of: banner, matching: find.text('Nermin Hanım')).evaluate().isNotEmpty;
      final hasBody = find.descendant(of: banner, matching: find.text(incoming.text)).evaluate().isNotEmpty;
      if (hasTitle && hasBody) found = true;
    }
    expect(found, isTrue, reason: 'Nermin Hanım mesaj balonu gelmeli');
    await tester.tap(find.byKey(const Key('os_banner')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Gündem:'), findsOneWidget);
    expect(find.text(incoming.text), findsOneWidget);
    expect(repo.slots[1]!.state.social.unreadFor('npc_anne'), 0);
    expect(tester.takeException(), isNull);
  });
}
