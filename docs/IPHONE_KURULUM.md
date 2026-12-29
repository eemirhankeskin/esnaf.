# iPhone 13’e IPA Kurulumu (Windows + Sideloadly)

Bu proje GitHub Actions’ta **imzasız** bir IPA üretir (`is-simulasyonu-unsigned.ipa`). İmzasız IPA doğrudan iPhone’a kurulamaz; Windows’ta Sideloadly ile kendi Apple ID’nle imzalayıp yükleyebilirsin.

## 1. IPA’yı indir

- GitHub deposunda **Actions → iOS IPA** çalışmasını aç.
- Başarılı çalışmanın altındaki **Artifacts** bölümünden `is-simulasyonu-unsigned-ipa` dosyasını indir ve ZIP’ten çıkar.
- `v*` etiketiyle yapılan çalışmalarda IPA ayrıca **Releases** sayfasına eklenir.

## 2. Sideloadly ile yükle

1. Windows’ta Sideloadly’yi aç ve iPhone 13’ü USB ile bağla.
2. Telefonda “Bu bilgisayara güven” uyarısını onayla; iTunes/Apple Devices sürücüleri kurulu olsun.
3. Sideloadly’de **IPA** alanına `is-simulasyonu-unsigned.ipa` dosyasını sürükle.
4. **Apple ID** alanına kendi Apple ID’ni yaz. Ücretsiz hesaplarda Sideloadly bir uygulama şifresi isteyebilir; Apple ID sayfasından uygulamaya özel şifre oluşturup onu kullanabilirsin.
5. **Start** ile imzalama ve yüklemeyi başlat. İşlem bitince uygulama ana ekranda **esnaf.** adıyla ve mavi zeminli beyaz sandalye logosuyla görünür.

## 3. İlk açılışta iPhone ayarları

- **Geliştirici Modu:** iOS 16+ için Ayarlar → Gizlilik ve Güvenlik → Geliştirici Modu’nu aç ve telefonu yeniden başlat. Bu seçenek görünmüyorsa uygulamayı bir kez açmayı dene.
- **Geliştiriciye güven:** Ayarlar → Genel → VPN ve Cihaz Yönetimi → Apple ID’ne ait geliştirici profiline güven.
- Uygulama açılmazsa iPhone’u bilgisayara bağlayıp Sideloadly’yi tekrar çalıştır.

## Süre ve sınırlar

- Ücretsiz Apple ID ile imzalanan uygulamalar genellikle **7 gün** sonra açılmaz; aynı IPA’yı Sideloadly ile yeniden imzalayabilirsin. Uygulama verileri silinmez.
- Aynı anda ücretsiz hesapla en fazla 3 uygulama etkin tutulabilir.
- Kalıcı kurulum için ücretli Apple Developer hesabı gerekir.
- Bu IPA **imzasız** üretilir; App Store dağıtımı veya TestFlight için Apple Developer sertifikası + provisioning profile gerekir.

## Sorun giderme

- **“Unable to install” / imzalama hatası:** Apple ID’nin iki adımlı doğrulaması açık olmalı; Sideloadly’de uygulama şifresi kullan ve farklı bir Bundle ID dene.
- **Uygulama hemen kapanıyor:** Geliştirici Modu ve cihaz yönetimi güvenini kontrol et; Sideloadly’de “Remove app extension” seçeneklerini kapatıp yeniden yükle.
- **Bağlantı kopuyor:** Orijinal/USB veri kablosu kullan, iPhone kilidini açık tut ve Apple Devices uygulamasını güncelle.
- **Kayıtlar:** Oyun tamamen çevrimdışıdır; kayıtlar uygulamanın cihaz içi Hive veritabanında tutulur. Uygulamayı silmek kayıtları da siler.
