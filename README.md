# İş Kurma ve Büyütme Simülasyonu

iPhone 13 hedefli, dikey ve çevrimdışı çalışan bir perakende işletme simülasyonu. Küçük bir marketi sipariş, fiyat, stok, personel ve nakit kararlarıyla yönetip 365 gün boyunca büyütmeye çalışırsın.

## Şu an çalışanlar (MVP)

- **Günlük simülasyon:** Ekonomi → teslimat → müşteri/seçim/satış → memnuniyet, sadakat, itibar → personel → gider/ödeme → kredi/mevduat → olaylar → günlük rapor.
- **Şirket ve mağaza:** Tek şirket, tek mağaza (her dükkânın adı `Şirketlerim` veya `Binalar` ekranından değiştirilebilir), 1.000 birim kapasite, kira/fatura/maaş tahakkukları. Varsayılanlar: “Yeni İşletme” / “Merkez Mağaza”.
- **Ürün ve tedarik:** 26 ürün, 5 kategori, 4 tedarikçi; teslim süresi, minimum sipariş, fiyat karşılaştırması, peşin ödeme, yoldaki mal, ağırlıklı ortalama maliyet.
- **Fiyat ve müşteri:** Manuel fiyat; ekonomik, standart ve premium segment; fiyat/kalite/itibar/stok etkisi; memnuniyet ve sadakat.
- **Personel:** İşe alım, çıkarma, maaş düzenleme; piyasa maaşı, memnuniyet, sadakat, hizmet kapasitesi.
- **Ekonomi:** Enflasyon, politika faizi, tüketici güveni, işsizlik, büyüme, döviz, arz-talep endeksi, mevsimsellik ve temel makro şoklar.
- **Finans ve bankacılık:** Çift kayıtlı defter, gelir tablosu, bilanço, 3 banka, eşit taksitli kredi, gecikme ücreti, vadeli mevduat, erken kapatma/bozma, son işlemler.
- **Raporlar:** Günlük rapor, haftalık ve aylık özetler; gelen kutusu; hedefler.
- **Kayıt:** Hive CE üzerinde 3 yuva, her işlemde otomatik kayıt, yedek başlık, kontrol toplamı ve sürüm migrasyon iskeleti.
- **Arayüz:** Referans tasarıma uygun açık pastel, yumuşak kartlar; mobil öncelikli 390×844 (iPhone 13) düzeni; Ana / Pazar / Finans / Gelen / Modül sekmeleri; sağ altta “Devam Et”.

## Ekran görüntüsü düzeni

| Sekme | İçerik |
|---|---|
| Ana | Şirket nabzı, şirket değeri + 7 günlük grafik, günlük özet, öncelikli işler, gelen kutusu önizlemesi, kasa ve depo kartları |
| Pazar | Ürün listesi, kategori filtresi, fiyat ve sipariş alt kartı, tedarikçiler, açık siparişler, Hızlı Sipariş |
| Finans | Net varlık, grafik, kasa/stok/borç kartları, yaklaşan ödemeler, kredi/mevduat pozisyonları, gelir tablosu, bilanço, işlemler |
| Gelen | Kategori filtreli mesajlar, okundu işaretleme, ilgili ekrana gitme |
| Modül | Şirketlerim, Personel, Binalar, Yönetim, Raporlar, Kayıtlar |

## Mimari

- `lib/core`: para (kuruş, tam sayı), oyun takvimi, deterministik xorshift RNG, tema.
- `lib/domain`: içerik tanımları, varlıklar, çift kayıtlı defter, günlük simülasyon fazları, komutlar, repository sözleşmeleri. Flutter/Hive bağımlılığı yoktur.
- `lib/application`: Riverpod oturum denetleyicisi; tüm mutasyonlar tek kuyruktan geçer.
- `lib/data`: JSON içerik yükleyici, Hive CE kayıt deposu, kodlayıcı ve migrasyonlar.
- `lib/features`: yalnızca arayüz, ekranlar, ortak soft/pixel bileşenleri.
- `assets/data`: denge ayarları, ürünler, tedarikçiler, segmentler, bankalar, olaylar, yeni oyun senaryosu.
- `assets/images`: pixel-art görseller için ayrılmış klasör.

Muhasebe, satış geliri ile satılan malın maliyetini ayırır; stok alımı gider değildir. Her işlem borç = alacak ve kasa ≥ 0 koşulundan geçer. Güncelleme önce çalışma kopyasında hesaplanır, başarılıysa `journal → backup → head` sırasıyla Hive’a yazılır; hata halinde yayınlanan durum değişmez.

## Kurulum ve test

Gereken: Flutter **3.41.5** (Dart 3.11.3).

```bash
flutter pub get
flutter analyze
flutter test
```

Test kapsamı: içerik ve başlangıç bilançosu, defter ve komutlar, fiyat esnekliği, günlük simülasyon değişmezleri, kredi/mevduat/gecikme, Hive kayıt-kurtarma-migrasyon, 30 ve 365 günlük denge simülasyonları, iPhone 13 boyutunda widget akışları.

## iOS / IPA

Bu proje yalnızca iOS hedeflidir (`ios/`), iPhone’a özeldir ve dikey kilitlidir.

- Windows’ta iOS derlemesi yapılamaz. Depodaki `.github/workflows/ios-ipa.yml` iş akışı `macos-15-intel` (Intel) üzerinde `flutter build ios --release --no-codesign` çalıştırır ve **imzasız** `is-simulasyonu-unsigned.ipa` dosyasını artifact olarak yükler. Intel runner, arm64 macOS kuyruğundaki kapasite sorununu aşmak için seçilmiştir.
- `main`/`master` dalına yapılan her push iş akışını tetikler. `v*` etiketi push edilirse IPA ayrıca GitHub Release’e eklenir.
- İmzasız IPA doğrudan kurulamaz. Windows’ta **Sideloadly** (veya AltStore) ile kendi Apple ID’ni kullanarak imzalayıp iPhone’a yükleyebilirsin. Ücretsiz Apple ID imzaları genellikle 7 gün geçerlidir.
- İmzalı dağıtım için Apple Developer sertifikası ve provisioning profile GitHub Secrets ile eklenmelidir; bu depo şu an yalnızca imzasız paket üretir.
- Bundle kimliği: `com.eemirhankeskin.ekonomioyun`; görünen ad: “İş Simülasyonu”.
- Adım adım Sideloadly kurulumu için: [`docs/IPHONE_KURULUM.md`](docs/IPHONE_KURULUM.md).

### Push kuralı

Bu depoya **kullanıcı açıkça onay vermeden `git push` yapılmaz**. Uzak depo: `https://github.com/eemirhankeskin/ekonomi-oyun.git`.

## Görsel varlıklar (pixel-art)

Arayüz modern ve yumuşak kalır; kart içi görseller detaylı pixel-art olarak eklendi. `assets/images/` altına konan dosyalar `PixelIllustration` bileşeniyle kullanılır.

- **Eklenenler:** `store_market.png` (şeffaf arka planlı, tabelası boş; dükkân adı tabelaya dinamik yazılır), `van.png` (tedarik sekmesi), `warehouse.png` ve `factory.png` (Binalar ekranındaki büyüme kartları), `app_icon.png` (iOS uygulama ikonu).
- **Beklenen diğerleri:** `office.png`, `mall_store.png`, `truck.png`, `parcel.png`, `bank.png`, `owner.png`, `employee_1.png` … `employee_4.png`, `cat_gida.png`, `cat_icecek.png`, `cat_temizlik.png`, `cat_atistirmalik.png`, `cat_temel.png`.

Kurallar: şeffaf arka planlı PNG, yaklaşık 96–160 px mantıksal pixel çözünürlüğün nearest-neighbor ile büyütülmüş hali, 3/4 veya yan görünüm, net koyu kontur, hafif doku, ortak palet ve ışık, yazı/logo yok. **Dükkân adları oyuncu tarafından değiştirilebildiği için mağaza görselindeki tabelada sabit bir isim olmamalıdır; tabelası boş/yazısız market görseli gerekir.** Görsellerin kendi şeffaf alfa kanalı korunur; yalnızca taşan boş kenarlar kırpılır.

## Kapsam dışı (sonraki sürümler)

Çoklu sektör, fabrika/üretim, çoklu şube, şirket türleri, şirket satın alma, holding, borsa/yatırım araçları, gelişmiş rakip AI, kampanya ve pazarlama, vergi/KDV, ürün fire/raf ömrü, otomatik sipariş, bulut kayıt.

## Notlar

- Ayrıntılı ajan çalışma kuralları `AGENTS.md` içindedir.
- `KARA_HAKAN` klasörü ayrı bir Godot projesidir; bu proje ona dokunmaz.
