# esnaf. — Genişleme Yol Haritası

> Bu belge oyunun **Business Simulation + Life Simulation + Social Simulation** hedefini ve
> sürüm bazlı genişleme planını tutar. Sıralama öneridir; kesin sürüm takvimi değildir.
> Uygulanan her dilim tamamlandıkça buradaki durum sütunu güncellenir.

## 1. Vizyon

Oyuncu sıfırdan başlar: kasasında **0 TL** vardır ve işini **kuruluş kredisi çekerek** kurar.
Küçük bir marketi yönetirken zamanla kendi hayatını, sosyal ilişkilerini, ailesini, mal varlığını
ve şirketlerini yöneten bir iş insanına dönüşür.

Uzun vadede oyuncu:
- Birden fazla şirketin sahibi olabilir.
- Ev, arsa ve ticari mülkler satın alabilir.
- Araç koleksiyonu oluşturabilir.
- Aile kurabilir, arkadaşlıklar geliştirebilir.
- İnsanlarla doğal dilde konuşabilir.
- Şirketlerini profesyonel yöneticilere bırakabilir.
- Yatırımlar yapabilir; ekonomik krizler ve kişisel sorunlarla mücadele edebilir.

Ekonomik ve sosyal hayat birbirinden bağımsız değildir: işini büyütmek için ailesine zaman
ayırmayan oyuncunun ilişkileri zayıflar; iyi ilişkiler ise iş fırsatları, ortaklıklar ve yeni
bağlantılar doğurur.

## 2. Sürüm yol haritası

| Sürüm | İçerik | Durum |
|---|---|---|
| İlk sürüm | Market, ekonomi, personel, bankalar | **Büyük ölçüde tamam** — üç banka, POS, kredi/mevduat, kredi notu, 0 sermaye + kuruluş kredisi, kayıt v3. Banka logoları bekleniyor. |
| Güncelleme 1 | NPC yüzleri, sosyal ilişkiler, sohbet | **Kısmen tamam** — NPC çekirdeği, kural tabanlı sohbet, ihtiyaç/hedef, puanlı utility AI kararları, önem puanlı olay hafızası, NPC inisiyatifi (kendiliğinden mesaj, okunmamış rozeti, gündem çubuğu), zaman blokları ve 5 sekmeli yapı çalışıyor. NPC/çalışan yüz portreleri (assetler) henüz yok. |
| Güncelleme 2 | Aile, ev, kişisel yaşam | Planlandı — aile büyütme, ev, kişisel ihtiyaç ve günlük program derinleşecek. |
| Güncelleme 3 | Araçlar ve araç galerisi | Planlandı — kişisel/ticari araç sahipliği, ikinci el piyasa, galeri sektörü. |
| Güncelleme 4 | Dükkân kiralama, satın alma, sözleşmeler | **Büyük ölçüde tamam** — Sahibinden ilan filtreleri/favoriler/detay, kira sözleşmesi maddeleri, deterministik pazarlık, taşınma, mevcut dükkânı satın alma, yıllık artış/yenileme, WhatsApp’tan mülk sahibiyle kira pazarlığı, kira ihlali (ihtar, hukuki tazminat, depozito kaybı), 90 günlük bakım olayları, kayıt v6. Eksikler: oyuncunun kendi ilanını vermesi, başkasına kiraya verme, araç/ev/arsa ilanları. |
| Güncelleme 5 | Arazi ve gayrimenkul | Planlandı — arsa/tarla/konut/ticari mülk alım-satımı, kira geliri, tadilat, portföy; gayrimenkul şirketi. |
| Güncelleme 6 | Kafe ve restoran | Planlandı — menü/reçete, malzeme tedariki, mutfak/servis personeli. |
| Güncelleme 7 | Yeni sektörler ve çoklu şirket yönetimi | Planlandı — galeri, giyim, elektronik, inşaat, lojistik, tarım, üretim, turizm, akaryakıt; müdür atama ve holding yapısı. |

## 3. İş yeri, sözleşme ve gayrimenkul sistemi (Güncelleme 4–5)

### 3.1 Gayrimenkul ve iş yeri işlemleri
İlk sürümde market işletmesi temel alınır; ilerleyen sürümlerde sistem genişletilir.

- Yeni dükkân kiralama; mevcut dükkânı satın alma.
- Kiralık ve satılık dükkân ilanları.
- Mülk sahibiyle görüşme ve pazarlık.
- Kira bedeli, depozito ve ödeme koşullarını belirleme.
- Kira süresi ve yenileme koşulları.
- Dükkânı başka bir kiracıya kiraya verme / satma.

### 3.2 Sözleşme sistemi (öncelikli)
Oyuncu yalnızca işletme yönetmez; kendi ticari kararlarını ve hukuki ilişkilerini de yönetir.

- Kira sözleşmesi ve gayrimenkul satın alma sözleşmesi oluşturma.
- Sözleşme süresi, kira artış oranı, depozito ve ödeme koşulları.
- Erken fesih şartları; bakım ve tadilat sorumluluğu.
- Özel maddeler ekleme/çıkarma; tarafların sözleşmeyi kabul etmesi.
- Sözleşme ihlali ve hukuki sonuçları.

**Tasarım ilkesi:** Sözleşmeler hazır şablonlardan üretilir ve oyuncu maddeleri
kişiselleştirebilir. Ancak her maddenin **ekonomik ve hukuki sonucu oyun kurallarıyla (tipli,
deterministik etkilerle) tanımlanır**; yerel AI yalnızca sözleşme metnini ve görüşmeleri doğal
dile çevirmeye yardımcı olur, sonucu asla AI belirlemez.

### 3.3 Arazi ve gayrimenkul yatırımları
- Tarla, imarlı arsa ve ticari arsa satın alma.
- Konut, bina ve dükkân satın alma; kiraya verme; alım-satım.
- Tadilat ve yenileme; bölgesel değer artışı/düşüşü; portföy oluşturma.
- İlerleyen aşamada oyuncunun kendi gayrimenkul şirketini kurabilmesi.

## 4. Yeni işletme sektörleri (Güncelleme 6–7)

Market başlangıç sektörü olarak kalır; yeni sektörler aynı işletme, ekonomi, çalışan, finans,
müşteri ve sözleşme altyapısını kullanır.

| Sektör | Öne çıkan mekanikler |
|---|---|
| Gayrimenkul şirketi | Ev/arsa/iş yeri alım-satımı, kiralama ve komisyon geliri, mülk portföyü |
| Otomobil galerisi | Araç alım-satımı, ikinci el piyasası, ekspertiz, stok yönetimi, galeri personeli |
| Kafe ve restoran | Menü/reçete yönetimi, malzeme tedariki, mutfak ve servis personeli, müşteri memnuniyeti |
| Sonraki fikirler | Giyim, elektronik, inşaat, nakliye/lojistik, tarım/hayvancılık, üretim/fabrika, otel/turizm, akaryakıt istasyonu |

## 5. Çalışan yüzleri ve karakter asset sistemi (Güncelleme 1–2)

Her çalışan yalnızca isim ve istatistikten oluşmaz; oyuncu onu görsel olarak tanır:
- Benzersiz yüz portresi; isim-soyisim, yaş, meslek/görev, kişilik özellikleri.
- Maaş, memnuniyet, sadakat, deneyim/yetenek, oyuncuyla ilişki, iş geçmişi.

Asset kuralları:
- Yüzler ayrı assetlerden oluşur (`assets/images/karakterler/` altında planlanır).
- Aynı yüz farklı çalışanlarda tekrar kullanılabilir; ancak **karakter kimliği kalıcı kaydedilir**
  (`EmployeeProfile`). Çalışan işten ayrılsa veya yıllar sonra tekrar karşılaşılsa tanınır.
- Orijinal PNG'nin şeffaf alfa kanalı korunur; arka plan kaldırma yapılmaz, yalnızca boş kenarlar kırpılır.

## 6. Banka logoları (bekleniyor)

Kullanıcıdan gelecek banka logoları için altyapı hazır:
- Oyun içi klasör: `assets/images/bankalar/` (README ve `pubspec.yaml` girişi eklendi).
- Ham yükleme klasörü: `benim yüklediğim assetler/bankalar/`.
- Beklenen dosyalar: `bank_tarim.png`, `bank_netpara.png`, `bank_emek.png`.
- `BankDef.logoAsset` alanı doldurulduğunda `BankLogo` bileşeni özgün vektör amblem yerine
  yüklenen görseli kullanır; dosya yoksa mevcut amblem yedeği görünür.

## 7. Mimaride şimdiden genişletilebilir tasarlanacak yapılar

Yeni sektörlerde tüm sistemleri yeniden yazmamak için aşağıdaki kavramlar ilk mimariden itibaren
genişletilebilir tutulur (henüz oyunda aktif olmayanlar için taslak sözleşmeler):

| Kavram | Sorumluluk | Notlar |
|---|---|---|
| `BusinessType` | İşletme türü/sektör tanımı (market, kafe, galeri…): gerekli personel rolleri, ürün/ürün grubu, gider kalemleri, müşteri kuralları | İçerik JSON'undan gelir; motorlar markete özel koşullar yerine tür parametreleri kullanır |
| `Property` | Dükkân, bina, arsa, konut: konum, alan, kapasite, değer, durum, bakım | Değer endeksle değişir; satılık/kiralık ilanları aynı varlıktan türetilir |
| `PropertyOwnership` | Malik veya kiracı ilişkisi: sahip, kiracı, sözleşme, depozito, başlangıç/bitiş | Bir mülkte aynı anda tek aktif mülkiyet/kiralama kaydı kuralı |
| `Contract` | Sözleşme başlığı ve tarafları + `ContractClause` listesi; durum (taslak, teklif, aktif, ihlal, fesih) | Maddeler tipli parametreler taşır; günlük simülasyonda yükümlülük üretir |
| `ContractTemplate` | Hazır sözleşme şablonu ve seçilebilir maddeler | Maddelerin metni şablondan gelir; etkiler oyun kurallarıyla doğrulanır |
| `EmployeeProfile` | Çalışanın kalıcı kimliği: yüz asseti, kişilik, geçmiş, deneyim, ilişki | İşten ayrılma arşivlenir; yeni bir çalışan aynı profili kullanmaz, yalnızca yüzü paylaşabilir |
| `NPCRelationship` | NPC'lerin birbirleriyle ve oyuncuyla ilişkisi; güven, hafıza, sosyal ağ | Sosyal sekmedeki `NpcState` bunun oyuncuya bakan yüzüdür |
| `AssetPortfolio` | Oyuncunun araç ve gayrimenkul varlıkları: edinme değeri, güncel değer, kullanım/kira durumu | Muhasebe özkaynağıyla mutabık olur; satışta kâr/zarar gerçekleşir |

**Mimari ilkeler**
- `GameState` tek kayıt köküdür; her yeni kalıcı alan `SaveCodec` sürümünü artırır ve eski
  kayıtlar migrasyonla yükseltilir (güncel biçim: v3).
- Para kuruş cinsinden tam sayı, oranlar baz puan, endeksler mikro birim; kayıtta `double` yok.
- Tüm parasal sonuçlar çift kayıtlı defterden (`LedgerWriter`) geçer; kasa ≥ 0, borç = alacak.
- Sözleşme ve mülk yükümlülükleri günlük simülasyon sırasına ayrı bir faz olarak eklenir
  (tahakkuk → ödeme → ihlal kontrolü → rapor).
- Simülasyon deterministiktir; AI metin/görüşme katmanında kalır, oyun sonuçları kapalı
  komutlardan ve tipli maddelerden gelir.
- Mevcut market işletmesi çalışmaya devam ederken yeni sistemler modüler eklenir; her dilim
  önce birim testleri ve 390×844 widget akışlarıyla doğrulanır.

## 8. Mevcut çalışan temel (bu yol haritası yazıldığında)

- Market yönetimi: 30 ürün (marka varyantları dahil), 5 kategori, 4 tedarikçi, fiyat/stok/sipariş/personel/raporlar.
- Ekonomi ve bankacılık: üç banka, POS, kredi/mevduat, 0–1900 kredi notu, ilişki seviyeleri.
- **Sıfır sermaye başlangıcı:** oyun 0 TL ile başlar; `startupLoanLimitKurus` tabanıyla
  kuruluş kredisi çekilir, kredi bankanın vadesiz hesabına yatar ve ilk siparişler buradan ödenir.
- **Denge ve borç kuralları (Aşama 2):** ödenmeyen yükümlülüklerde günlük %0,25 gecikme tazminatı,
  kredi notu düşüşü, ödenmeyen maaşlarda çalışan memnuniyeti ve hafıza kaybı, fırın borç limiti
  (₺3.400) ve teslimat kesintisi, 3/6/10 günlük iflas riski eşikleri ve iflas eden kayıtta
  gün ilerletmenin engellenmesi.
- Yaşam ve sosyal katman: 15 NPC, kural tabanlı sohbet, ihtiyaç/hedef, puanlı utility AI,
  önemli olay hafızası, NPC inisiyatifi, zaman blokları, enerji/moral/sosyal ihtiyaç, müşteri şikâyet çözümü.
- Mesajla işlem: tedarikçiye yazılan sipariş (“20 tane cips”, “2 koli süt”), bankaya yazılan
  talimatlar (yatır/çek/kredi/mevduat/POS), mülk sahibiyle kira pazarlığı ve çalışanın satış
  verisine dayalı sipariş/indirim önerileri; Mahalle Fırını’nın günlük otomatik ekmek teslimatı.
- Sahibinden ve sözleşme derinleştirme (Aşama 3): ilan filtreleri, favoriler, ilan detayı,
  WhatsApp’tan kira pazarlığı, kira ihlali ihtar/hukuki tazminat/depozito kaybı, 90 günlük bakım olayları.
- Arayüz: **telefon kabuğu (Aşama 1)** — ana ekran, uygulama ızgarası ve dock; WhatsApp, Mail,
  Bankacılık, Pazar, Şirketim, Çalışanlar, Sahibinden, e-Devlet, Yaşam, Ayarlar uygulamaları tek
  kayıttan yönetilir; pixel-art asset sistemi ve `esnaf.` markası.

## Gelecek faz notları: NPC pilotu, iç mekânlar ve gerçekçi sohbet

- **İçeri girilebilir binalar ve hizmetler:** Haritadaki binaların kodları kalıcı kimlik olarak korunacak; isimleri gerçekçi ve anlamlı olacak (apartman/site, iş merkezi, dükkân, cami, okul vb.). İleride binalara girilip hizmet alınabilecek, içerideki kişilerle tanışılabilecek.
- **NPC pilotu (~40.000 özün):** Ad, soyad, meslek, maaş, mal varlığı ve ilişki ağı olan deterministik NPC'ler. Oyuncu oyuna kimseyi tanımadan başlar; işe gidip iş arkadaşlarıyla tanışır, zamanla ilişki kurar ve mesajlaşabilir.
- **Gerçekçi sohbet:** Bir sonraki fazda kural tabanlı diyalog yerine gerçekçi/bağlamlı sohbet katmanı; mekanik sonuçlar (para, itibar, ilişki, üretim) yine tipli ve deterministik kurallardan gelecek. Yerel LLM adaptörü eklendiğinde yalnızca metin üretimi değişecek.
- **Kimlik kuralı:** Bina/ilan kimlikleri (`b_*`, `prop_*`, `osm_*`) sabit kalır; yalnızca görünen adlar ve açıklamalar yenilenir.
