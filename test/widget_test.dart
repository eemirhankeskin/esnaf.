import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/app/app.dart';
import 'package:is_simulasyonu/application/session/providers.dart';
import 'package:is_simulasyonu/domain/entities/finance.dart';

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

  testWidgets('iPhone 13 boyutunda yeni oyun, sipariş, gün ilerletme ve sekmeler', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);

    expect(find.text('Merhaba, Patron'), findsOneWidget);
    expect(find.text('Yeni Oyun'), findsNWidgets(3));

    await tester.tap(find.text('Yeni Oyun').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    expect(find.text('Şirket nabzı'), findsOneWidget);
    expect(find.text('Şirket değeri'), findsOneWidget);
    expect(find.byKey(const Key('advance_day_button')), findsOneWidget);
    expect(repo.slots.length, 1);

    // Pazar sekmesi
    await tester.tap(find.byKey(const Key('nav_1')));
    await tester.pumpAndSettle();
    expect(find.text('Stok değeri'), findsOneWidget);
    await tester.tap(find.text('Hızlı Sipariş'));
    await tester.pumpAndSettle();
    expect(find.textContaining('sipariş oluşturuldu'), findsOneWidget);
    expect(repo.slots[1]!.state.orders, isNotEmpty);

    // Ürün kartı aç, fiyatını değiştir, kapat
    await tester.tap(find.text('Ekmek 250 g').first);
    await tester.pumpAndSettle();
    expect(find.text('Tedarikçi teklifleri'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '14,00');
    await tester.tap(find.text('Fiyatı Kaydet'));
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.products['p_ekmek']!.priceKurus, 1400);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('Tedarikçi teklifleri'), findsNothing);

    // Günü ilerlet -> günlük rapor kartı
    await tester.tap(find.byKey(const Key('advance_day_button')));
    await tester.pumpAndSettle();
    expect(find.text('1 Ocak 2026 tamamlandı'), findsOneWidget);
    await tester.tap(find.text('Tamam'));
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.day, 1);

    // Finans sekmesi
    await tester.tap(find.byKey(const Key('nav_2')));
    await tester.pumpAndSettle();
    expect(find.text('Net varlık'), findsOneWidget);
    expect(find.text('Hesaplar'), findsOneWidget);
    await tester.tap(find.text('Bilanço'));
    await tester.pumpAndSettle();
    expect(find.text('Bilanço eşitliği'), findsOneWidget);
    expect(find.text('Dengeli'), findsOneWidget);
    await tester.tap(find.text('Gelir'));
    await tester.pumpAndSettle();
    expect(find.text('Net kâr'), findsOneWidget);

    await tester.tap(find.text('Banka'));
    await tester.pumpAndSettle();
    expect(find.text('Kredi notun'), findsOneWidget);
    expect(find.text('Bankalarım'), findsOneWidget);
    await tester.ensureVisible(find.text('Tarım Bankası'));
    await tester.tap(find.text('Tarım Bankası'));
    await tester.pumpAndSettle();
    expect(find.text('Vadesiz Hesap Aç'), findsOneWidget);
    await tester.tap(find.text('Vadesiz Hesap Aç'));
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.banking.hasAccount('bank_tarim'), isTrue);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // Gelen kutusu
    await tester.tap(find.byKey(const Key('nav_3')));
    await tester.pumpAndSettle();
    expect(find.text('Gelen Kutusu'), findsOneWidget);

    // Modül ızgarası ve alt ekranlar
    await tester.tap(find.byKey(const Key('nav_4')));
    await tester.pumpAndSettle();
    expect(find.text('Modüller'), findsOneWidget);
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
    await tester.tap(find.byKey(const Key('subpage_back')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Raporlar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Hafta'), findsWidgets);
    await tester.tap(find.byKey(const Key('subpage_back')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Binalar'));
    await tester.pumpAndSettle();
    expect(find.text('Büyüme planı'), findsOneWidget);
    expect(find.text('Depo'), findsWidgets);
    await tester.tap(find.byKey(const Key('subpage_back')));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('kredi ve mevduat alt kartı açılır; mevcut kayıt ana menüden yüklenir', (tester) async {
    final repo = MemoryGameRepository();
    await pumpApp(tester, repo);
    await tester.tap(find.text('Yeni Oyun').first);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('nav_2')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kredi Al'));
    await tester.pumpAndSettle();
    expect(find.text('Krediyi Kullan'), findsOneWidget);
    await tester.ensureVisible(find.text('Krediyi Kullan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Krediyi Kullan'));
    await tester.pumpAndSettle();
    expect(repo.slots[1]!.state.finance.loans.length, 1);
    expect(repo.slots[1]!.state.finance.accounts[Accounts.loanPrincipal], -2000000);

    await tester.tap(find.text('Mevduat Aç'));
    await tester.pumpAndSettle();
    expect(find.text('Mevduatı Aç'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('Mevduatı Aç'), findsNothing);

    // Kayıtlar ekranından ana menüye dönüp kaydı yeniden yükle.
    await tester.tap(find.byKey(const Key('nav_4')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kayıtlar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Kayıt 1'), findsWidgets);
    await tester.ensureVisible(find.text('Ana Menüye Dön'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ana Menüye Dön'));
    await tester.pumpAndSettle();
    expect(find.text('Merhaba, Patron'), findsOneWidget);

    await tester.tap(find.text('Devam Et').first);
    await tester.pumpAndSettle();
    expect(find.text('Şirket nabzı'), findsOneWidget);
    expect(repo.slots[1]!.state.finance.loans.length, 1);
  });
}
