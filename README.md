# esnaf. — İş ve Yaşam Simülasyonu

iPhone 13 hedefli, dikey ve çevrimdışı çalışan bir işletme, yaşam ve sosyal simülasyonu. Küçük bir marketi sipariş, fiyat, stok, personel ve nakit kararlarıyla yönetip büyütürken ilişkiler kurar, günlük zamanını ve kendi hayatını yönetirsin.

## Şu an çalışanlar (MVP)

- **Günlük simülasyon:** Ekonomi → teslimat → müşteri/seçim/satış → memnuniyet, sadakat, itibar → personel → gider/ödeme → kredi/mevduat → olaylar → günlük rapor.
- **Şirket ve mağaza:** Tek şirket, tek mağaza (her dükkânın adı `Şirketlerim` veya `Binalar` ekranından değiştirilebilir), 1.000 birim kapasite, kira/fatura/maaş tahakkukları. Varsayılanlar: “Yeni İşletme” / “Merkez Mağaza”.
- **Sıfır sermaye ve kuruluş kredisi:** Oyuna **0 TL** ile başlanır. Şirketin net varlığı ve kârı yokken `startupLoanLimitKurus` tabanı devreye girer; oyuncu Finans → Banka → Kredi Al ekranından kuruluş kredisi çeker. Kredi bankanın vadesiz hesabına yatar, ilk siparişler buradan ödenir; ilk taksit 30 gün sonradır. Yeni oyun mesajları, öncelikli işler kartı ve karşılama ekranı bu akışa göre yönlendirir.
- **Ürün ve tedarik:** 30 ürün (süt ve cips üçer markaya ayrılmıştır; marka adları `assets/data/brands.json` içinden düzenlenir), 5 kategori, 4 tedarikçi; teslim süresi, minimum sipariş, fiyat karşılaştırması, peşin ödeme, yoldaki mal, ağırlıklı ortalama maliyet. Her ürünün koli adedi (`caseSize`) tanımlıdır; sipariş kartında **adet veya koli modu**, +/- düğmeleri ve **klavyeyle miktar girişi** vardır. **Ekmek** tedarikçi siparişiyle alınmaz: Mahalle Fırını her sabah ekmek stoğunu 40 adede tamamlar, bedel fırın borcu (`liability.bakeryPayable`) olarak yazılır ve ödeme gününde kasadan düşer. Fırın borcu **₺3.400** kredi limitine ulaşırsa teslimat durur (limit az kaldıysa kısmi teslim yapılır), ödeme yapılınca yeniden başlar.
- **Fiyat ve müşteri:** Manuel fiyat; ekonomik, standart ve premium segment; fiyat/kalite/itibar/stok etkisi; memnuniyet ve sadakat.
- **Personel:** İşe alım, çıkarma, maaş düzenleme; piyasa maaşı, memnuniyet, sadakat, hizmet kapasitesi.
- **Ekonomi:** Enflasyon, politika faizi, tüketici güveni, işsizlik, büyüme, döviz, arz-talep endeksi, mevsimsellik ve temel makro şoklar.
- **Finans ve bankacılık:** Çift kayıtlı defter, gelir tablosu, bilanço, **üç özgün banka (Tarım Bankası, NetPara, Emek Bankası)**: banka kartı görünümleri/amblemleri, her bankada ayrı tutulan vadesiz hesap bakiyeleri (parayı istediğin hesapta tutabilir, bankalar arası transfer edebilirsin), serbest nakit ↔ vadesiz hesap, bankalar arası transfer ve banka bazlı ücretler, POS başvurusu/değiştirme (komisyon, hesaba geçiş süresi, aylık ücret, gecikmeli tahsilat alacağı), 7/30/90/180/365 günlük vadeli mevduat ve erken bozma, banka politikalarına göre eşit taksitli kredi, 0–1900 kredi notu ve yedi derece, banka bazlı limit/faiz/risk primi, asgari not ve büyük kredi eşiği, müşteri ilişkisi seviyeleri (0–5) ve faiz/POS indirimleri. Her banka uygulamasının kredi başvurusu kendine özgüdür ve yalnızca o bankanın şartlarını gösterir (Tarım: klasik kırmızı-krem form; NetPara: dijital hızlı tutar çipleri; Emek: kurumsal vade planı).
- **Mesajla işlem ve çalışan önerileri:** Tedarikçi ve banka sohbetlerine doğal Türkçe yazılan mesajlar işleme dönüşür. Örn. tedarikçiye “yarına 20 tane cips istiyorum” veya “2 koli süt istiyorum” yazınca sipariş oluşur (minimum sipariş kuralı uygulanır); bankaya “10.000 TL yatır”, “5.000 TL çek”, “50 bin TL kredi 12 ay”, “30 gün vadeli 20 bin TL mevduat aç”, “POS başvurusu” yazınca ilgili işlem yapılır. Anlaşılamayan veya yetersiz nakit durumları sohbet içinde açıklayıcı yanıtla döner. Mağaza çalışanı haftalık satış verisine göre kendiliğinden **“bu hafta şu kadar sattık, şu kadar sipariş verelim”** veya **“bu ürüne ilgi yok, indirim yapalım”** önerisi atar; mesajın altındaki düğmeyle öneri tek tıkla uygulanır.
- **Tarih ve saat gösterimi:** Ekranlarda “Gün N” sayacı yerine oyun takvimindeki tarih gösterilir (ör. “1 Ocak 2026 tamamlandı”, sipariş teslim tarihi, kredi vadesi, mevduat vadesi, işlem tarihleri, kayıt özetleri). Durum çubuğunda deterministik oyun saati görünür (09:00 başlar; harcanan her zaman bloğu 3 saat ilerletir).
- **Raporlar:** Günlük rapor, haftalık ve aylık özetler; gelen kutusu; hedefler.
- **Yaşam ve sosyal katman (yeni vizyon – ilk dilim):** 15 NPC (aile, arkadaşlar, çalışan, banka temsilcileri, tedarikçiler, müşteriler) kişilik, güven, ilişki, sadakat, hafıza ve konu bekleme süresiyle tutulur. Oyuncunun enerji, moral, sosyal ihtiyaç ve günlük 4 zaman bloğu vardır; sohbet/vakit geçirme/dinlenme zaman harcar, sipariş/fiyat/kredi işlemleri harcamaz. Kural/template tabanlı deterministik diyalog motoru (banka faiz/POS, tedarikçi teklifleri, çalışan memnuniyeti, müşteri fiyat/deneyim yorumları gibi güncel oyun verisini kullanır) çalışır; yerel LLM sonradan aynı arayüze adaptör olarak bağlanacak. İhmal edilen yakın ilişkiler gün geçtikçe zayıflar. Müşteri sohbetlerinde bozuk ürün şikâyetini çözmek gibi seçenekler şirket itibarını ve segment memnuniyetini etkiler. **NPC zekâsı:** Her NPC’nin bir ihtiyacı/gündemi vardır (aile/arkadaş vakit ister, çalışan zam veya moral desteği bekler, tedarikçi sipariş bekler, müşteri fiyat/ürün geri bildirimi verir, banka mevduat teklif eder). Deterministik **utility AI** her gün olası eylemleri puanlar (vakit iste, zam iste, sipariş hatırlat, şikâyet et, öv, mevduat teklif et, küs) ve eşiği geçen en yüksek puanlı eylemi seçer. NPC’ler **kendiliğinden mesaj atar** (Sohbet sekmesinde okunmamış “yeni” rozeti, sohbette gündem çubuğu); her eylem ve sohbet yanıtı için birden fazla metin varyantı vardır, gün ve kişiye göre deterministik seçilir ve ardışık mesajlar aynı cümleyi tekrarlamaz. **Olay hafızası** önem puanıyla tutulur: ödeme gecikmesi (85), doğum gününü unutma (90), sipariş verme (35), zam yapma (55), fiyat şikâyeti (50) gibi kayıtlar; düşük önemli eski anılar silinir, önemliler kalıcıdır. Doğum günleri `npcs.json` içinde tanımlıdır.
- **Sahibinden, sözleşmeler ve dükkân kiralama/satın alma (Aşama 3):** 4 mülk ilanı (Merkez, Cumhuriyet Caddesi, Sakin Sokak, Şehir AVM) ve 4 konum (farklı yaya trafiği, kapasite ve kira). Sahibinden uygulamasında **Tümü / Kiralık / Satılık / Favoriler** filtreleri, ilan favorileme, ilan detay kartı ve mülk sahibiyle WhatsApp üzerinden pazarlık vardır. Mevcut dükkân devralınan sözleşmeyle başlar; başka bir dükkâna taşınılabilir (eski sözleşme erken fesih tazminatıyla kapatılır, yeni depozito ödenir, stok/sipariş kapasitesi kontrol edilir) veya mevcut dükkân peşin satın alınarak kiradan kurtulunur. Kira sözleşmesi maddeleri: süre (6/12/24/36 ay), yıllık kira artışı (%10–40), depozito (1–3 ay), erken fesih tazminatı (0–3 ay) ve bakım sorumluluğu (kiracı ise aylık kiranın %3’ü gider yazılır). Ev sahibi kabulü deterministik pazarlık kurallarıyla hesaplanır; yıllık artış ve süre sonu yenilemesi günlük simülasyonda işler. **Sözleşme ihlali:** Kira 3 gün gecikirse mülk sahibinden WhatsApp ihtarı ve hafıza kaydı gelir; 7 gün gecikince 2 aylık hukuki tazminat borca eklenir, kredi notu 15 düşer ve ihlal sürerken taşınılırsa depozito iade edilmez. **Bakım olayı:** Sözleşmenin her 90. gününde bakım gideri oluşur; sorumluluk kiracıdaysa yarım aylık kira gider yazılır, malikteyse masrafı mülk sahibi karşılar. Mülk sahipleri (Hasan Bey, Selin Hanım, Nuri Bey, AVM Yönetimi) WhatsApp’ta Emlak kategorisindedir; “kirayı 19.200 TL yapalım” gibi yazılan teklif kabul sınırının üzerindeyse ilan kirası kalıcı olarak düşer.
- **Denge ve borç kuralları (Aşama 2):** Ödeme gününde (ayın 5’i) karşılanamayan maaş, kira, fatura, diğer gider ve fırın borcu için her gün **%0,25 gecikme tazminatı** işler (`expense.fees` → `liability.otherPayable`); ilk gün kredi notu 10 puan düşer ve gecikme günleri kredi notu hedefini ayrıca aşağı çeker. Ödenemeyen maaşlar çalışan memnuniyetini/sadakatini her gün 2 puan düşürür ve çalışanın hafızasına “Maaşını ödemedin.” (önem 90) yazar. Özkaynak negatifken ödenmemiş borçla geçen günler sayılır: 3. ve 6. günde “İflas riski” uyarıları, 10. günde **iflas** gelir; iflas eden kayıtta gün ilerletilemez, ana ekran ve Bankacılık ekranı uyarı gösterir, Ayarlar’dan yeni oyun başlatılabilir.
- **Kayıt:** Hive CE üzerinde 3 yuva, her işlemde otomatik kayıt, yedek başlık, kontrol toplamı ve **v1 → v2 → v3 → v4 → v5 → v6 kayıt migrasyonu** (v2: banka kimlikleri, 0–1000 kredi notu → 0–1900, yeni bankacılık alanları; v3: sosyal/yaşam durumu; v4: sözleşmeler, mülk alanları, kira depozitosu/gayrimenkul varlıkları ve fesih tazminatı hesabı; v5: `liability.bakeryPayable`, gecikme gün sayacı, distress gün sayacı ve iflas bayrağı; v6: sözleşmelerde ihlal gün sayacı, ilan favorileri ve WhatsApp pazarlığıyla anlaşılan kiralar).
- **Arayüz (telefon kabuğu – Aşama 1):** Referans tasarıma uygun açık pastel, yumuşak kartlar; mobil öncelikli 390×844 (iPhone 13) düzeni. Oyun artık bir **telefon ana ekranı** üzerinden oynanır: durum çubuğu, karşılama/günün özeti widget’ı, uygulama ikonları ızgarası ve altta **dock** (Ana Ekran + WhatsApp/Bankacılık/Pazar/Sahibinden). “Devam Et” 1. sayfada 2x2 widget olarak yer alır ve sayfayla birlikte kayar. Uygulama adları/ikonları tek bir kayıttan (`lib/features/phone/app_registry.dart`) yönetilir; sonradan isim/ikon revizyonu ekran kodunu değiştirmez.

## Yeni nesil telefon OS arayüzü

Arayüz artık iOS hissi veren bir telefon işletim sistemidir: duvar kâğıtlı ana ekran (Ayarlar’dan 6 hazır duvar kâğıdı), 1. sayfada sabit 2x2 **Devam Et** ve taşınabilir 2x2 **hava durumu** widget’ı, yatay kaydırılan uygulama sayfaları, sabit **dock (Telefon, Safari, Mail, Ayarlar)**, üstten aşağı çekilen **bildirim merkezi** ve her biri tam ekran açılan uygulamalar. Yeni oyun yalnızca sistem uygulamalarıyla (AppMarket, Telefon, Mail, Kamera, Takvim, Notlar, Borsa, Safari, Ayarlar, Sağlık) başlar; diğer tüm uygulamalar AppMarket’ten ücretsiz indirilir. Uygulama ve widget’lar ana ekranda uzun basıp sürüklenerek taşınır/yer değiştirir; Gün widget’ı silinemez ama taşınabilir, Hava Durumu kaldırılıp yeniden eklenebilir. Yeni güne geçince o günün tüm mail/para/mesaj/telefon bildirimleri hemen değil, 2 dakika içinde rastgele zamanlarda balon olarak gelir. Uygulamalar: **NetWork.** (profil, iş ilanları, başvuru, maaş hesabı, vardiya çalışma), WhatsApp, Sahibi.com, **üç ayrı banka uygulaması** (Tarım Bankası, NetPara, Emek Bankası; ayrı vadesiz bakiye, IBAN transferi, kredi, mevduat, POS, **banka kartı ve kredi kartı**), Tube, Garaj, Mail, Takvim, Notlar, Telefon (konu kısayolları), Safari, Borsa, Kamera, Ayarlar, Şirketim (şirket kurulumu), Pazar, Çalışanlar, Yaşam, e-Devlet. IBAN ile dışarıya gönderilen kişisel transferler özkaynaktan çıkar (`equity.drawings` — Sahibe ödemeler); çalışan/tedarikçi/mülk sahibi ödemeleri ilgili borç/gidere yazılır ve ilişki/hafızayı günceller. Kayıt biçimi **v16**’dır (eski kayıtlar v1→…→v16 zinciriyle yükseltilir). Borsa uygulaması dinamik hisse fiyatları, alım-satım, 30 günlük temettü, fiyat grafiği ve şirket haberleri içerir; Kamera fotoğrafları kalıcı galeriye kaydedilir; canlı bildirim balonu ana ekranda da görünür. Sahibi.com → İlan ver sekmesinde dükkânın sahibi olan oyuncu Kiralık/Satılık ilanı yayınlayabilir; ilana müşteri NPC’lerinden teklifler gelir, oyuncu teklifi kabul, ret veya karşı teklifle yanıtlar (satışta dükkân devredilir ve kâr/zarar yazılır; kirada her ay `income.rent` geliri yatar). Üç günde bir biri oyuncuyu arar; gelen arama tam ekran açılmadan üstten inen balonla gelir ve **Reddet** veya **Aç** seçilir, açılan görüşme süresi ve ilişki etkisiyle kaydedilir. Mail’de ödenebilir bildirimlerde **Öde** düğmesi vardır: banka seçilir, ilgili banka uygulaması alıcı/IBAN/tutar hazır transfer alt kartıyla açılır ve yalnızca **Gönder**’e basmak kalır.

## Telefon uygulamaları

| Uygulama (id) | İçerik |
|---|---|
| **Ana Ekran** | Tarih/durum çubuğu, “Merhaba, Patron” kartı (kasa, enerji, zaman blokları), günün özeti/yönlendirme widget’ı, uygulama ızgarası |
| **WhatsApp** (`whatsapp`) | Aile, Sosyal, Şirket, Banka, Ticaret, Müşteriler kategorileri; kişi kartları ve okunmamış “yeni” rozeti; birebir sohbet, gündem/ihtiyaç çubuğu, cevap seçenekleri, tedarikçi/banka için serbest mesaj kutusu, çalışan öneri düğmeleri, önem sıralı hafıza, aile/arkadaşlarla vakit geçirme |
| **Mail** (`mail`) | Gelen Kutusu: bildirim listesi, okundu işaretleme, uygulama içi mail detayı, ödenebilir bildirimlerde Öde → banka seçimi → hazır transferli banka uygulaması (raporlar Şirketim → Modüller → Raporlar’dadır) |
| **Banka uygulamaları** (`bank_tarim`, `bank_netpara`, `bank_emek`) | Her bankada ayrı vadesiz hesap/bakiye, IBAN transferi, bankalar arası transfer, kredi ve bankaya özgü başvuru ekranı, mevduat, POS ve **Kartlar** (banka kartı + kredi kartı başvurusu, kart numarası/CVV/son kullanma, dondurma/iptal, kredi kartı limit/ekstre/borç ödeme) |
| **Pazar** (`market`) | Ürün listesi, kategori filtresi, fiyat ve sipariş alt kartı (adet/koli modu, klavyeyle miktar girişi), Mahalle Fırını günlük ekmek tedariki, tedarikçiler, açık siparişler, Hızlı Sipariş |
| **Şirketim** (`company`) | Şirket kurulmadan önce şirket kurulum ekranı (şirket adı ve “Şirketi Kur”); kurulunca “Özet” (şirket nabzı, değer, grafik, öncelikli işler) ve “Modüller” (Şirketlerim, Personel, Binalar, Yönetim, Raporlar, Kayıtlar, Sözleşmeler) |
| **Çalışanlar** (`employees`) | Personel listesi, işe alım, maaş düzenleme, işten çıkarma; ekip ve maaş yükü |
| **Sahibinden** (`classifieds`) | Dükkân ilanları (Tümü / Kiralık / Satılık / Favoriler filtreleri, favorileme, ilan detayı), kira sözleşmeleri, ihlal takibi, bakım olayları, satın alma/taşınma, kendi ilanına gelen alıcı/kiracı teklifleri (kabul/ret/karşı teklif), kira geliri ve mülk sahibiyle WhatsApp pazarlığı — ileride araç/ev/arsa ilanları |
| **e-Devlet** (`edevlet`) | Şirket kaydı, tapu/mülk durumu, sözleşme erişimi, borç ve yükümlülük özeti; tapu devri/araç tescili/vergi “yakında” |
| **Yaşam** (`life`) | Oyuncu profili, günlük zaman blokları (4), enerji/moral/sosyal ihtiyaç, “Evde dinlen”, yakınlar listesi ve ilişki durumları |
| **AppMarket** (`appmarket`) | Sistem uygulaması; Keşfet / Widgetlar / Yüklü sekmeleri, ücretsiz uygulama indirme-kaldırma, Hava Durumu widget’ı ekleme/kaldırma |
| **NetWork.** (`network`) | Profil düzenleme, 10 iş ilanı, başvuru takibi, teklif kabul/ayrılma, maaş hesabı seçimi, vardiya çalışıp günlük ücret kazanma ve beceri geliştirme |
| **Harita** (`harita`) | OpenStreetMap verisinden çevrimdışı renkli İstanbul haritası (pilot 6 ilçe, gerçek yollar, bina ayak izleri, POI’ler); satılık binalar, dokununca bilgi kartı ve “Buraya Git” rota önizlemesi; OSM atfı |
| **Tube** (`tube`) | Koyu/kırmızı kısa video akışı; reklam izleme (5 sn, günde 3 hak), izlenen reklam başına ₺25 reklam geliri, toplam kazanç ve kalan hak |
| **Garaj** (`garage`) | Kişisel araçlar (satma, ustaya yazma), 18 modellik sıfır araç kataloğu, günlük ikinci el ilanları, oto galeri kurma + toptan araç alıp satışa çıkarma, araç kondisyon/arıza takibi |
| **Ayarlar** (`settings`) | Kayıt yuvaları, oturum yönetimi, ana menüye dönüş |

## Mimari

- `lib/core`: para (kuruş, tam sayı), oyun takvimi, deterministik xorshift RNG, tema.
- `lib/domain`: içerik tanımları, varlıklar, çift kayıtlı defter, günlük simülasyon fazları, komutlar, repository sözleşmeleri. Flutter/Hive bağımlılığı yoktur.
- `lib/application`: Riverpod oturum denetleyicisi; tüm mutasyonlar tek kuyruktan geçer.
- `lib/data`: JSON içerik yükleyici, Hive CE kayıt deposu, kodlayıcı ve migrasyonlar.
- `lib/features`: yalnızca arayüz, ekranlar, ortak soft/pixel bileşenleri.
- `assets/data`: denge ayarları, ürünler, markalar (`brands.json`), tedarikçiler, segmentler, konumlar, mülk ilanları (`properties.json`), bankalar, olaylar, yeni oyun senaryosu, NPC tanımları (`npcs.json`).
- `assets/images`: pixel-art görseller için ayrılmış klasör.

Muhasebe, satış geliri ile satılan malın maliyetini ayırır; stok alımı gider değildir. Her işlem borç = alacak ve kasa ≥ 0 koşulundan geçer. Güncelleme önce çalışma kopyasında hesaplanır, başarılıysa `journal → backup → head` sırasıyla Hive’a yazılır; hata halinde yayınlanan durum değişmez.

## Kurulum ve test

Gereken: Flutter **3.41.5** (Dart 3.11.3).

```bash
flutter pub get
flutter analyze
flutter test
```

Test kapsamı: içerik ve başlangıç bilançosu, defter ve komutlar, fiyat esnekliği, günlük simülasyon değişmezleri, kredi/mevduat/gecikme, Hive kayıt-kurtarma-migrasyon (v1 → v16), denge/borç kuralları (gecikme tazminatı, fırın limiti, iflas), Sahibinden ilanları/favoriler, kendi ilanına gelen teklifler (kabul/ret/pazarlık, satış ve kira geliri), WhatsApp kira pazarlığı, kira ihlali ve bakım olayları, sosyal/yaşam komutları, NPC utility AI ve mesaj çeşitliliği, sözleşme/gayrimenkul, fırın ve mesajla işlemler, telefon konu kısayolları, mail ödeme akışı, gelen arama kabul/red, banka bazlı kredi başvuru arayüzleri, AppMarket kurulum/kaldırma ve ana ekran sürükle-bırak, NetWork. profil/başvuru/çalışma/maaş hesabı, banka kartı/kredi kartı sistemi, şirket kurulumu, Tube reklam geliri, araç alım-satımı/galeri/bakım/usta mesajlaşması, banka hesaplarının ayrı bakiyeleri, oyun saati, 30 ve 365 günlük denge simülasyonları, iPhone 13 boyutunda telefon kabuğu ve uygulama akışları.

## iOS / IPA

Bu proje yalnızca iOS hedeflidir (`ios/`), iPhone’a özeldir ve dikey kilitlidir.

- Windows’ta iOS derlemesi yapılamaz. Depodaki `.github/workflows/ios-ipa.yml` iş akışı `macos-15-intel` (Intel) üzerinde `flutter build ios --release --no-codesign` çalıştırır ve **imzasız** `is-simulasyonu-unsigned.ipa` dosyasını artifact olarak yükler. Intel runner, arm64 macOS kuyruğundaki kapasite sorununu aşmak için seçilmiştir.
- `main`/`master` dalına yapılan her push iş akışını tetikler. `v*` etiketi push edilirse IPA ayrıca GitHub Release’e eklenir.
- İmzasız IPA doğrudan kurulamaz. Windows’ta **Sideloadly** (veya AltStore) ile kendi Apple ID’ni kullanarak imzalayıp iPhone’a yükleyebilirsin. Ücretsiz Apple ID imzaları genellikle 7 gün geçerlidir.
- İmzalı dağıtım için Apple Developer sertifikası ve provisioning profile GitHub Secrets ile eklenmelidir; bu depo şu an yalnızca imzasız paket üretir.
- Bundle kimliği: `com.eemirhankeskin.ekonomioyun`; görünen ad: **esnaf.**; uygulama ikonu ve açılış ekranı mavi zemin üzerindeki beyaz monoblok sandalye pixel-art logosudur (`assets/images/app_icon.png`).
- Adım adım Sideloadly kurulumu için: [`docs/IPHONE_KURULUM.md`](docs/IPHONE_KURULUM.md).

### Push kuralı

Bu depoya **kullanıcı açıkça onay vermeden `git push` yapılmaz**. Uzak depo: `https://github.com/eemirhankeskin/ekonomi-oyun.git`.

## Görsel varlıklar (pixel-art)

Arayüz modern ve yumuşak kalır; kart içi görseller detaylı pixel-art olarak eklendi. `assets/images/` altına konan dosyalar `PixelIllustration` bileşeniyle kullanılır.

- **Eklenenler:** `binalar/store_market.png` (şeffaf arka planlı, tabelası boş; dükkân adı tabelaya dinamik yazılır), `araclar/van.png`, `binalar/warehouse.png`, `binalar/factory.png`, `binalar/mall_store.png`, `araclar/truck.png` (Binalar ekranındaki büyüme kartları), `nesneler/parcel.png` (boş sipariş görseli), `gida/product_ekmek.png`, `gida/product_sut.png`, `gida/product_yumurta.png`, `gida/product_peynir.png` (ürün kartları), `markalar/supplier_anadolu.png`, `markalar/supplier_marmara.png`, `markalar/supplier_zafer.png`, `markalar/supplier_berrak.png` (tedarikçi logoları), `app_icon.png` (iOS uygulama ikonu).
- **Klasör düzeni:** `assets/images/{binalar,bankalar,araclar,gida,markalar,nesneler}/`; ham yüklemeler `benim yüklediğim assetler/{binalar,bankalar,araclar,gida,markalar,nesneler}/` altında kategorilere ayrılmıştır.
- **Banka logoları (bekleniyor):** `bankalar/bank_tarim.png`, `bankalar/bank_netpara.png`, `bankalar/bank_emek.png`. Görseller geldiğinde `banks.json` içindeki ilgili bankaya `logoAsset` yazılır; `BankLogo` otomatik olarak görseli kullanır, dosya yoksa mevcut vektör amblem görünür.
- **Beklenen diğerleri:** `office.png`, `bank.png`, `owner.png`, `employee_1.png` … `employee_4.png` (çalışan/NPC yüzleri), `cat_gida.png`, `cat_icecek.png`, `cat_temizlik.png`, `cat_atistirmalik.png`, `cat_temel.png`.

Kurallar: şeffaf arka planlı PNG, yaklaşık 96–160 px mantıksal pixel çözünürlüğün nearest-neighbor ile büyütülmüş hali, 3/4 veya yan görünüm, net koyu kontur, hafif doku, ortak palet ve ışık, yazı/logo yok. **Dükkân adları oyuncu tarafından değiştirilebildiği için mağaza görselindeki tabelada sabit bir isim olmamalıdır; tabelası boş/yazısız market görseli gerekir.** Görsellerin kendi şeffaf alfa kanalı korunur; yalnızca taşan boş kenarlar kırpılır.

## Genişleme yol haritası

Ayrıntılı sürüm planı, iş yeri/gayrimenkul ve sözleşme sistemi, yeni sektörler, çalışan yüzleri ve genişletilebilir mimari taslakları için: [`docs/ROADMAP.md`](docs/ROADMAP.md).

Avukat ve muhasebeci sistemi, reklam ve pazarlama kampanyaları, indirim/kampanya yönetimi, ek kredi türleri (rotatif, kredi kartı, teminatlı, yatırım), kredi yapılandırma ve fiziksel banka şubesi görselleri henüz uygulanmadı. Banka kimliği şimdilik özgün amblem, renk, banka kartı görünümü ve banka detay ekranıyla temsil edilir; kullanıcıdan gelecek banka logoları `assets/images/bankalar/` klasörüne eklenecek.

## Kapsam dışı (sonraki sürümler)

Çoklu sektör, fabrika/üretim, çoklu şube, şirket türleri, şirket satın alma, holding, borsa/yatırım araçları, gelişmiş rakip AI, vergi/KDV, ürün fire/raf ömrü, otomatik sipariş, bulut kayıt. Sürüm bazlı plan için `docs/ROADMAP.md` esas alınır.

## Notlar

- Ayrıntılı ajan çalışma kuralları `AGENTS.md` içindedir.
- `KARA_HAKAN` klasörü ayrı bir Godot projesidir; bu proje ona dokunmaz.
