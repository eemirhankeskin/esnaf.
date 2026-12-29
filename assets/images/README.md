# Pixel görseller (detaylı pixel-art)

Klasör düzeni:
- `binalar/`: `store_market.png`, `warehouse.png`, `factory.png`, `mall_store.png`
- `bankalar/`: banka logoları (`bank_tarim.png`, `bank_netpara.png`, `bank_emek.png`) — kullanıcıdan bekleniyor; `banks.json` içindeki `logoAsset` alanına yazılır
- `araclar/`: `van.png`, `truck.png`
- `gida/`: `product_ekmek.png`, `product_sut.png`, `product_yumurta.png`, `product_peynir.png`
- `markalar/`: `supplier_anadolu.png`, `supplier_marmara.png`, `supplier_zafer.png`, `supplier_berrak.png`
- `nesneler/`: `parcel.png`
- Kök: `app_icon.png` (esnaf. uygulama logosu: mavi zemin üzerinde beyaz monoblok sandalye; iOS AppIcon seti ve açılış ekranı için kaynak)

Kurallar:
- Orijinal şeffaf alfa kanalı korunur; yalnızca boş kenarlar kırpılır, arka plan yeniden kaldırılmaz.
- PNG; içinde yazı/logo olması gerekiyorsa bu bir marka/ürün görselidir, aksi halde yazısız olmalıdır.
- Mağaza tabelası boş olmalıdır; dükkân adı oyuncu tarafından değiştirilebildiği için tabelaya uygulama tarafından dinamik yazılır.
- Yeni görseller geldiğinde ilgili alt klasöre uygun adla eklenir ve `pubspec.yaml`/içerik JSON'undaki yol güncellenir.
