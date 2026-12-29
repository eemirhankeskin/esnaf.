# İş Kurma ve Büyütme Simülasyonu — Ajan Notları

## İletişim ve çalışma şekli
- Kullanıcıyla Türkçe konuş.
- Aynı anda tek ve küçük bir özellik üzerinde çalış; her adımda testleri çalıştır.
- Mevcut çalışan sistemi gereksiz yere yeniden yazma.
- Kullanıcının dosyalarını izinsiz silme veya üzerine yazma.
- İş sonunda değişen dosyaları, nasıl test edildiğini ve test edilemeyenleri yaz.

## Git ve GitHub
- Uzak depo: `https://github.com/eemirhankeskin/ekonomi-oyun.git`
- **Her `git push` işleminden önce kullanıcıdan açık onay al.** Onay olmadan push yapma.
- Küçük ve açıklayıcı yerel commit'ler kullan.
- Bu proje `KARA_HAKAN` klasöründen bağımsızdır; o projeye ve deposuna dokunma.

## Hedef platform ve teslimat
- Oyun **iPhone 13, yalnızca iOS** hedeflidir. Arayüz dikey (portrait) ve iPhone 13'ün 390×844 mantıksal çözünürlüğüne göre tasarlanır.
- Windows'ta iOS/IPA derlenemez. IPA, GitHub Actions macOS çalıştırıcısında `flutter build ios --release --no-codesign` ile imzasız üretilir ve `Payload/Runner.app` olarak paketlenir; kullanıcı Sideloadly/AltStore gibi bir araçla kendi Apple ID'siyle imzalar.
- İmzalı dağıtım gerekiyorsa Apple Developer sertifikası ve provisioning profile GitHub Secrets üzerinden eklenmelidir; sertifika yoksa imzalı IPA üretilmiş sayılmaz.
- Android/Windows platform klasörleri teslim öncesi kaldırılır; geliştirme sırasında yalnızca yerel önizleme için tutulabilir.

## Ürün yönü
- Flutter, Dart, Riverpod, Hive CE, JSON, Flutter Test; oyun tamamen çevrimdışı.
- Mobil öncelikli, dikey ve ferah kart arayüzü: açık pastel mavi/lavanta zemin, yumuşak gölgeli beyaz kartlar, tek mavi vurgu, pill etiketler, yüzen alt navigasyon.
- Kart içi görseller: **detaylı pixel-art** (net koyu kontur, hafif doku, 3/4 veya yan görünüm, ortak palet/ışık). Oyun hamuru/clay stili kullanılmaz. Görseller `assets/images/` altına şeffaf PNG olarak konur; yoksa ikon yedeği gösterilir.
- **Her dükkânın adı değiştirilebilir olmalıdır** (`StoreCommands.renameStore`). Varsayılan adlar marka gibi sabitlenmez. Bu yüzden mağaza görsellerinde tabelada sabit isim/isim yazısı olmamalıdır (boş tabela veya yazısız vitrin).
- Ana sekmeler: Ana, Pazar, Finans, Gelen, Modül. Diğer ekranlara Modül ızgarasından gidilir.
- MVP: tek şirket, tek dükkân, tek şube; ürün, stok, tedarik, manuel fiyat, 3 segment, satış, personel, enflasyon/talep, kredi/mevduat, rapor, gelen kutusu, kayıt.
- Kapsam dışı (MVP): çoklu sektör, fabrika, şirket satın alma, holding, borsa, gayrimenkul portföyü, gelişmiş rakip AI, kampanya, vergi, fire.

## Mimari kurallar
- `domain` saf Dart'tır; Flutter/Hive import etmez. `data` Hive ve JSON'a bağlıdır; `application` Riverpod oturumunu yönetir; `features` yalnızca arayüzdür.
- Para kuruş cinsinden tam sayı; oranlar baz puan; endeksler mikro birim. Kayıtta `double` yok.
- Nakit, stok ve kâr merkezi çift kayıtlı defter (`LedgerWriter`) üzerinden değişir. Kasa negatif olamaz; borç = alacak.
- Satış geliri ile satılan malın maliyeti ayrı işlemlerdir. Stok alımı gider değildir; maliyet satışta giderleşir (ağırlıklı ortalama).
- Simülasyon deterministiktir: motorlarda `DateTime.now()`, `Random()`, `String.hashCode` kullanılmaz. Tohumlar `deriveSeed(seed, gün, akış)` ile üretilir.
- Gün ilerletme tek bir kopya üzerinde çalışır; hata olursa yayınlanan durum değişmez. Başarılı sonuç `revision` artırılarak kaydedilir.
- İçerik JSON'dan gelir; kayıtta içerik kopyası değil ID'ler ve dinamik durum tutulur.
- Kod dosyalarını mümkün olduğunca ~150 satır civarında ve tek sorumlulukla tut; mantıksız bölme yapma.

## Günlük simülasyon sırası
1. Ekonomi ve piyasa endeksleri
2. Teslimatlar
3. Müşteri trafiği, segment seçimi, satış ve SAT
4. Memnuniyet, sadakat, itibar
5. Personel tahakkuku ve memnuniyeti
6. Kira/fatura/diğer tahakkuk ve ödemeleri
7. Kredi taksitleri, gecikme, mevduat faizi ve vadesi
8. Olaylar / gelen kutusu
9. Günlük rapor
10. Bütünlük kontrolü ve kayıt

## Kayıt
- Hive CE; `slot_<id>` kutularında `head`, `backup` ve `journal_<revision>`.
- Commit sırası: journal → backup → head. `head` kontrol toplamı ve şema doğrulaması ile yüklenir; bozuksa `backup`'a dönülür.
- Kayıt yuvası 3 tanedir; her gün ilerletme ve her komut otomatik kaydedilir.
