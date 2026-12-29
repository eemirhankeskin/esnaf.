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
- Uygulamanın adı **esnaf.** (küçük harf, sonda nokta); logosu mavi zemin üzerinde beyaz monoblok plastik sandalye pixel-art görselidir (`assets/images/app_icon.png`, iOS `AppIcon.appiconset` ve LaunchScreen).
- Mobil öncelikli, dikey ve ferah kart arayüzü: açık pastel mavi/lavanta zemin, yumuşak gölgeli beyaz kartlar, tek mavi vurgu, pill etiketler, yüzen alt navigasyon.
- Pazar sipariş kartı: her tedarikçi teklifinde adet/koli modu, +/- düğmeleri ve klavyeyle miktar girişi vardır. Koli adedi `products.json → caseSize` alanından gelir; koli modunda miktar koli sayısıdır, siparişe `koli × caseSize` adet olarak yazılır (min. koli = `ceil(minOrderQty / caseSize)`). `ProductDef.caseSize` en az 1 olmalıdır.
- Kart içi görseller: **detaylı pixel-art** (net koyu kontur, hafif doku, 3/4 veya yan görünüm, ortak palet/ışık). Oyun hamuru/clay stili kullanılmaz. Görseller `assets/images/` altına şeffaf PNG olarak konur; yoksa ikon yedeği gösterilir.
- **Her dükkânın adı değiştirilebilir olmalıdır** (`StoreCommands.renameStore`). Varsayılan adlar marka gibi sabitlenmez. Bu yüzden mağaza görsellerinde tabelada sabit isim/isim yazısı olmamalıdır (boş tabela veya yazısız vitrin).
- Arayüz **telefon kabuğu** (Aşama 1): Ana ekran + uygulama ızgarası + alt dock (Ana Ekran + WhatsApp/Bankacılık/Pazar/Sahibinden) + yüzen “Devam Et”. Uygulama tanımları tek yerde: `lib/features/phone/app_registry.dart` (`PhoneAppDef`: id, başlık, ikon, renk, rozet, dock, comingSoon). Ad/ikon revizyonları yalnızca buradan yapılır.
- Uygulama kimlikleri: `whatsapp` (ChatScreen), `mail` (MailScreen: Bildirimler = InboxScreen + Raporlar), `bank` (FinanceScreen), `company` (CompanyScreen), `market` (MarketScreen), `employees` (EmployeesScreen embedded), `classifieds` (ContractsScreen embedded — Sahibinden), `edevlet` (EDevletScreen), `life` (LifeScreen), `settings` (SavesScreen embedded). Ana ekran `PhoneHomeScreen`, dock `PhoneDock`.
- Hedef tür: Business Simulation + Life Simulation + Social Simulation. İşletme çekirdeği korunarak üzerine yaşam/sosyal katman modüler eklenir.
- MVP: tek şirket, tek dükkân, tek şube; ürün, stok, tedarik, manuel fiyat, 3 segment, satış, personel, enflasyon/talep, kredi/mevduat, rapor, gelen kutusu, kayıt; ek olarak NPC/sosyal çekirdek, kural tabanlı sohbet, zaman blokları ve enerji/moral/sosyal ihtiyaç.
- Henüz kapsam dışı (sonraki aşamalar): müşteriyle mağaza içi çok turlu pazarlık/şikâyet akışı (L4’ün kalanı), araç ve gayrimenkul sahipliği (L5), gerçek yerel LLM adaptörü (L6), aile/evlilik/çocuk, avukat-muhasebeci, reklam/kampanya, ek kredi türleri, çoklu sektör, fabrika, holding, borsa, vergi, fire.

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

## Bankacılık kuralları (v1.1)
- Banka kimlikleri `bank_tarim`, `bank_netpara`, `bank_emek`; eski `bank_guven`/`bank_anadolu`/`bank_halk` yalnızca migrasyonda eşlenir.
- `BankingState.demandBalances` vadesiz hesap kırılımıdır; `toplam vadesiz ≤ asset.cash` ve `serbest nakit = asset.cash − toplam vadesiz` değişmezleri her commit’te doğrulanır. Vadesiz hesaplar genel defterde ayrı hesap değildir; toplam likit `asset.cash` altında izlenir.
- `LedgerWriter` nakit azalışında önce serbest nakdi, sonra sıralı vadesiz hesapları kullanır; transfer ücreti `cashFromBankId` ile kaynak bankadan düşülür. POS tahsilatı, kredi kullanımı ve mevduat dönüşü ilgili bankanın vadesiz hesabına `BankingOps.creditDemand` ile yazılır.
- Kredi notu 0–1900’dür; `FinanceEngine` her gün `BankMath.creditScoreTarget` hedefine doğru 1 puan yaklaşır. Zamanında taksit +4, ilk gecikme −30, erken kapatma +8 puandır. Banka ilişkisi ayrı `BankRelationship.points` ile tutulur (20 puan = 1 seviye, en fazla 5).
- Kredi faizi = politika faizi + banka marjı + risk primi − ilişki indirimi; mevduat faizi = politika faizi + banka marjı + vade primi. Oranlar `banks.json` ve `balance.json` içinden yönetilir.
- **Sıfır sermaye başlangıcı:** Yeni oyun `startingCashKurus = 0` ile başlar. Kredi limiti hesabında net varlık ve kâra dayalı tabanın yanında `balance.json → startupLoanLimitKurus` (150.000 TL) tabanı uygulanır: `availableLoanLimit = max(assetPart + profitPart, startupLoanLimitKurus) × krediNotuKatsayısı − kullanılanAnapara`. Böylece yeni işletme kuruluş kredisi çekebilir; kredi ilgili bankanın vadesiz hesabına yatar (toplam likit `asset.cash` artar, serbest nakit artmaz) ve sipariş ödemeleri `LedgerWriter` üzerinden vadesiz hesaptan düşer. `test/test_helpers.dart` içinde gerçek sıfır sermayeli oyun `newTestGame`, sermaye gerektiren eski senaryolar `fundedTestGame` kullanır.
- Banka logoları geldiğinde `assets/images/bankalar/bank_<id>.png` olarak eklenir ve `banks.json` içindeki bankaya `logoAsset` yazılır; `BankLogo` görseli kullanır, dosya yoksa vektör amblem yedeği çalışır.
- POS: kartlı satışta brüt gelir `income.sales`, net alacak `asset.posReceivable`, komisyon `expense.posCommission` olarak kaydedilir; tahsilat `posReceivable` → `asset.cash` + vadesiz hesap olarak `posSettlementDays` sonra gerçekleşir. POS aylık ücreti `expense.bankFees`’tir.
- Transfer ücreti `expense.bankFees`; transferin kendisi toplam nakdi değiştirmez. `assertBalanced` ayrıca `asset.posReceivable = bekleyen net POS tahsilatları` eşitliğini doğrular.
- Kayıt biçimi v5’tir; v1→v2→v3→v4→v5 zinciri işler. v1→v2 kredi notunu 1.9 ile ölçekler, banka kimliklerini eşler, bankacılık alanlarını ekler; v2→v3 sosyal/yaşam durumunu; v3→v4 sözleşmeleri, maliyet hesaplarını ve devralınan kira sözleşmesini; v4→v5 `liability.bakeryPayable` hesabını, `FinanceState.overduePayableDays / distressDays / bankrupt` alanlarını ekler.

## Sözleşme ve gayrimenkul kuralları (v1.2)
- İlanlar `assets/data/properties.json` içindedir (`id`, `name`, `type`, `locationId`, `sizeM2`, `capacityUnits`, `monthlyRentKurus`, `depositMonths`, `salePriceKurus` [0 = satılık değil], `landlordName`). Konumlar `locations.json`: `loc_merkez`, `loc_cadde`, `loc_semt`, `loc_avm` (farklı `baseTraffic` ve kapasite).
- `ContractsState.contracts` listesi `Contract` kayıtlarını tutar (`kind`: `kira` | `satin_alma`; `status`: `active` | `terminated` | `completed` | `expired`). Aktif kira `ContractsState.activeLease` ile bulunur. `Store.propertyId` bulunulan ilanı, `Store.owned` dükkânın satın alınıp alınmadığını gösterir.
- `MarketMath.monthlyRent`: `store.owned` ise 0; aktif kira varsa `contract.monthlyRentKurus × CPI` (sözleşme kirası nominal, endeksle güncellenir); aktif sözleşme yoksa eski kayıt uyumu için piyasa kirası formülü. Devralınan başlangıç sözleşmesi `monthlyRentKurus = balance.monthlyRentKurus × konum çarpanı`, `annualIncreaseBps = 0`, `maintenanceResponsible = malik`, `depositKurus = 0`, `earlyTerminationPenaltyMonths = 1` olduğundan eski denge testleriyle birebir uyumludur.
- Pazarlık kuralları `ContractMath`: taviz puanları (baz puan) — süre 6 ay −200 / 12 ay 0 / 24 ay +300 / 36 ay +500; yıllık artış her %5 fark için ±100 (referans %20); depozito 1 ay −100 / 2 ay 0 / 3 ay +100; bakım kiracıda +200 / malikte −200; erken fesih 0 ay −100 / 1 ay 0 / 2 ay +100 / 3 ay +200. Kabul sınırı = `asking × (10000 − clamp(toplamTaviz, 0, 2000)) ~/ 10000`; teklif bu sınırın altındaysa reddedilir. AI pazarlık sonucunu belirlemez.
- `ContractCommands.signLease`: kapasite (`reservedCapacityUnits ≤ property.capacityUnits`), taviz onayı, eski depozito iadesi (`asset.rentDeposit` → `asset.cash`), eski sözleşme erken fesih tazminatı (`expense.contractPenalty` / `asset.cash`), yeni depozito (`asset.rentDeposit` / `asset.cash`) sırasıyla çalışır; eski sözleşmeyi `terminated` yapar, yeni sözleşmeyi ekler, `store` konum/kapasite/mülkünü günceller. Yetersizlikte `GameException` fırlatır, çalışma kopyası yayınlanmaz.
- `ContractCommands.buyCurrentProperty`: yalnızca mevcut dükkân satılıksa; depozito iadesi, ardından peşin bedel (`asset.property` / `asset.cash`), eski kira `completed`, `store.owned = true`, `satin_alma` sözleşmesi (`completed`) eklenir. Satın alınca kira tahakkuku işlemez.
- `ContractEngine` günlük olarak (ekonomi sonrası, gider öncesi) süresi dolan kira sözleşmelerini aynı süreyle uzatır ve `nextIncreaseDay` gelen sözleşmelerde `monthlyRentKurus` tutarını `annualIncreaseBps` kadar artırır; gelen kutusuna `target: 'contracts'` mesajı düşer. Kiracı bakımı üstlendiyse `ExpenseEngine` günlük bakım tahakkukunu `expense.other` / `liability.otherPayable` üzerinden yazar (aylık kiranın %3'ü).
- UI: `lib/features/contracts/contracts_screen.dart`, `lease_sheet.dart`, `purchase_sheet.dart`; Şirket → Modüller → **Sözleşmeler**. Finans bilançosu yeni `asset.rentDeposit` ve `asset.property` kalemlerini, gelir tablosu fesih tazminatını `feeExpense` içinde gösterir.

## Sosyal ve yaşam katmanı (yeni vizyon)
- NPC tanımları `assets/data/npcs.json` içindedir (`id`, `name`, `category`, `dialogueKind`, `role`, `bio`, `personality`, `linkedId`, varsayılan güven/ilişki/sadakat). Kategoriler: `aile`, `sosyal`, `sirket`, `banka`, `ticaret`, `musteri` (ileride `emlak`, `otomobil`).
- Dinamik durum `SocialState` içindedir: `player` (ad, enerji, moral, sosyal ihtiyaç, `timeSlotsLeft`), `npcs` (`NpcState`: güven, ilişki, sadakat, son etkileşim günü, `needLevel`, `lastProactiveDay`, en fazla 12 önem sıralı `NpcMemory`, `topicLastUsedAt`) ve `messages` (`ChatMessage`: `read`, `proactive`; en fazla 300).
- Tüm sosyal değerler 0–100 arasındadır. Sohbet seçenekleri `DialogueEngine` tarafından deterministik üretilir; LLM eklendiğinde yalnızca metin üretimi değişecek, mekanik sonuçlar `DialogueOption` alanlarından gelecek.
- `SocialCommands.sendChatMessage` mesajları, güven/ilişki/sadakat değişimini, hafızayı ve konu bekleme süresini işler. `spendTimeWithNpc` yalnızca aile/sosyal kişilerle ve 1 zaman bloğu harcayarak çalışır; `restAtHome` 1 blok harcar. Bu komutların muhasebe etkisi yoktur.
- Gün sonunda `SocialEngine` zaman bloklarını 4’e yeniler, enerjiyi +18 (en fazla 100), sosyal ihtiyacı −2 yapar; 3+ gündür ilgilenilmeyen aile/arkadaş ilişkisini −1 (çift farklarda güveni de −1) düşürür.
- Sohbet UI: `lib/features/chat/chat_screen.dart` (kategoriler + Bildirimler), `chat_thread_screen.dart` (balonlar, cevap seçenekleri, hafıza, vakit geçirme); yaşam UI: `lib/features/life/life_screen.dart`; Şirket sekmesi: `lib/features/company/company_screen.dart`.
- Müşteri diyalogları (`Sohbet → Müşteriler`) şu an temel düzeydedir: bozuk ürün şikâyetini çözme seçeneği itibar (+1) ve segment memnuniyetini (+2) etkiler; fiyat/deneyim/öneri seçenekleri yorum ve hafıza üretir. Çok turlu pazarlık/indirim ve mağaza içi anlık müşteri olayları henüz yoktur.
- Sıradaki aşamalar: L4’ün kalanı (çok turlu mağaza içi müşteri diyalogları, indirim/pazarlık ve satış/tekrar gelme etkileri); L5 araç ve gayrimenkul; L6 tek yerel LLM adaptörü (kural motoru yedek).

### NPC utility AI, ihtiyaç ve hafıza (v1.3)
- **İhtiyaç/hedef:** `NpcUtilityAi.goalFor` her NPC için `(etiket, 0–100 needLevel)` üretir. Aile/arkadaş: `gap×14 + (100−ilişki)×0.25` (gap = son etkileşimden bu yana gün); çalışan: düşük maaş oranı ×400 + (100−memnuniyet)/3; tedarikçi: `20 + siparişsizGün×4`; müşteri: fiyat endeksi ve memnuniyetten; banka: kredi notu eşiği altındaysa yüksek. `needLevel` günlük sosyal fazda güncellenir; sohbet −15, vakit geçirme −40, sipariş/zam olayları ayrıca düşürür.
- **Puanlı karar (utility AI):** `NpcUtilityAi.run` (SocialEngine sonunda, günlük) her NPC için eylem adaylarını puanlar: aile/arkadaş `ask_time` (eşik 45) ve koşullu `sulk` (gap ≥ 5 ve ilişki < 50; yüksek puan, ilişki −2); çalışan `ask_raise` (maaş/piyasa < 1) ve `complain` (memnuniyet < 50); tedarikçi `ask_order`; müşteri `complaint` (fiyat ≥ %102 veya memnuniyet < 50), `praise`, `product_request`; banka `offer_deposit` (nakit ≥ ₺50.000 ve vadeli mevduat yok). Bekleme süresi `topicLastUsedAt['auto:<eylem>']` ile tutulur; eşiği (45) geçen en yüksek puanlı eylem gerçekleşir. Determinizm için rastgelelik yoktur.
- **İnisiyatif:** Seçilen eylem `ChatMessage(fromPlayer:false, proactive:true, read:false)` olarak eklenir; Sohbet kişi kartında “N yeni” rozeti, alt navigasyon rozetinde `inbox okunmamış + social.totalUnreadMessages` gösterilir. Sohbet açılınca `SocialCommands.markChatRead` okundu yapar; cevap yazmak/vakit geçirmek de mevcut mesajları okundu işaretler. Sohbet ekranı `Gündem: <etiket>` ve ihtiyaç çubuğunu gösterir.
- **Olay hafızası:** `NpcMemory.importance` 0–100. `NpcState.pruneMemories`: 60+ günlük ve önem < 35 veya 120+ günlük ve önem < 70 anılar silinir; en fazla 12 anı tutulur, en düşük önemli (eşitlikte en eski) atılır. Olay kancaları `NpcEvents` ile: sipariş (`supplierOrdered`, önem 35, aynı gün tek kayıt, `supplier_order_day`), maaş değişimi (`salaryChanged`, zam 55 / indirim 70), kredi gecikmesi (`loanLate`, 85), taksit ödemesi (`loanPaid`, zamanında 55 / gecikmeli 45). Doğum günleri `npcs.json → birthdayMonth/birthdayDay`; gün içinde etkileşim yoksa “Doğum gününü unuttun.” (90, ilişki −3, güven −2) + kırgın inisiyatif mesajı, etkileşim varsa “Doğum gününü kutladın.” (80, ilişki +3).
- **Genişleme yol haritası:** `docs/ROADMAP.md` içindedir (sürüm tablosu, iş yeri/sözleşme sistemi, arazi-gayrimenkul, yeni sektörler, çalışan yüzleri, genişletilebilir mimari taslakları: `BusinessType`, `Property`, `PropertyOwnership`, `Contract`, `ContractTemplate`, `ContractClause`, `EmployeeProfile`, `NPCRelationship`, `AssetPortfolio`). Yeni sektör ve sözleşme işlerinde önce bu belge güncellenir; sözleşme etkileri AI’ya bırakılmaz, tipli ve deterministik kurallarla tanımlanır. Banka logoları kullanıcıdan bekleniyor (`assets/images/bankalar/`).

### Fırın, mesajla işlem ve çalışan önerileri (v1.4)
- **Fırın:** `assets/data/bakery.json` (`name`, `productId = p_ekmek`, `dailyTargetStock = 40`, `unitPriceKurus = 850`). `GameContent.fromMaps` fırın ürününü tedarikçi tekliflerinden çıkarır; `validate` fırın ürünü için teklif olmamasını, diğer ürünler için teklif olmasını zorunlu tutar. `BakeryEngine.run` her gün ekonomi/sözleşme fazından sonra, teslimat ve satıştan önce stoğu `dailyTargetStock`a tamamlar (kapasite sınırına kadar): borç `asset.inventory` / `liability.otherPayable`, ödeme günü `ExpenseEngine` diğer ödeneklerle birlikte kasadan öder. İlk gün gelen kutusuna tanıtım mesajı düşer. Ürün kartında tedarikçi teklifleri yerine “Fırın tedariki” kartı, Tedarik sekmesinde Mahalle Fırını kartı görünür. `quickOrder` ve tedarikçi mesajları ekmek için sipariş oluşturamaz. Test yardımcısı `deepStockGame` ekmek stoğunu fırın fiyatıyla doldurur.
- **Serbest mesajla işlem:** `ChatMessage` alanları `actionKind`, `actionData`, `actionDone` (opsiyonel, JSON'da uyumlu). `MessageActionCommands.sendChatText` yalnızca `supplier` ve `bank` NPC'leri için çalışır; `ChatTextParser` Türkçe karakterleri katlar, ürün adı/token eşleşmesi ve miktar (`20 tane`, `2 koli` → `koli × caseSize`) çıkarır; tutar (`10.000 TL`, `50 bin`, `2,5 milyon`) ve süre (`30 gün`, `12 ay`) ayrıştırır. Tedarikçi: ilgili teklifle `MarketCommands.placeOrder` (miktar minOrderQty altındaysa minimuma yükseltilir, 500 üstü reddedilir); banka: `mevduat` → `openDeposit`, `kredi` → `takeLoan`, `yatir` → hesap yoksa `openDemandAccount` + `depositToDemand`, `cek/cekil` → `withdrawFromDemand`, `pos` → `applyPos`, aksi halde yardım metni. Başarısız/ anlaşılmayan istekler işlem yapmadan oyuncu mesajı + NPC yanıtı olarak sohbete eklenir (revision +1). Başarılı işlemde ilgili komutun muhasebesi korunur, sohbete oyuncu mesajı ve NPC yanıtı eklenir, NPC `lastInteractionDay`/`needLevel` güncellenir.
- **Çalışan önerileri:** `NpcUtilityAi._employeeReorderSuggestion` son 7 raporun `topProducts` toplamından en çok satan ürünü seçer; hedef `max(2×minStock, 2×haftalıkSatış)`, eksik varsa, kapasite ve nakit yetiyorsa en hızlı/ucuz teklifle `actionKind: 'order'` mesajı üretir (puan 52+). `_employeeDiscountSuggestion` son 7 günde üst sıralarda olmayan, stoğu minStock üzerinde duran ürünü seçer; fiyatı %10 indirir (maliyetin %105'inin altına inmez, 10 kuruşa yuvarlanır) ve `actionKind: 'discount'` mesajı üretir (puan 50+). `MessageActionCommands.executeChatAction` `order` için `MarketCommands.placeOrder`, `discount` için `MarketCommands.setPrice` çalıştırır, mesajı `actionDone = true` yapar, NPC yanıtı ve hafıza ekler; aynı öneri ikinci kez uygulanamaz.
- **UI:** `ChatThreadScreen` tedarikçi/banka sohbetlerinde alt kısımda `chat_message_field` + `chat_send_button` gösterir; öneri mesajlarının altında `chat_action_<messageId>` düğmesi (uygulanınca “Uygulandı” etiketi) bulunur.

### Telefon kabuğu (Aşama 1)
- `HomeShell` artık `_appId` (null = ana ekran) ve `IndexedStack` ile çalışır; `_indexedAppIds` sırası: whatsapp, mail, bank, company, market, employees, classifieds, edevlet, life, settings. `MailScreen` ve `CompanyScreen` kendi `ValueNotifier` sekmelerini kullanır (`_mailMode`, `_companyView`).
- `SubPageScaffold(embedded: true)` kendi `Scaffold`/`SafeArea`/geri düğmesi yerine başlık + içerik sütunu döndürür; gömülü uygulamalarda (`EmployeesScreen`, `ContractsScreen`, `SavesScreen`, `ReportsScreen`, `EDevletScreen`) kullanılır. Çıkış dock’taki `phone_home_button` iledir.
- Derin bağlantılar (`_openTarget`): `market→market`, `finance→bank`, `inbox→mail(0)`, `chat→whatsapp`, `life→life`, `modules→company(Modüller)`, `contracts→classifieds`, `personnel→employees`, `reports→mail(1)`, `saves→settings`; `companies/buildings/management` hâlâ `Navigator.push` ile açılır.
- Rozetler: `mail` = okunmamış gelen kutusu, `whatsapp` = okunmamış NPC mesajları, `bank` = gecikmiş ya da 2 gün içinde vadesi gelen kredi sayısı. Ana ekran widget’ı (günün özeti) duruma göre Bankacılık/Pazar uygulamasına yönlendirir.
- Test anahtarları: `phone_home_button`, `dock_app_<id>`, `app_icon_<id>`, `advance_day_button`, `edevlet_contracts_button`. Widget testleri 390×844’te telefon kabuğu üzerinden akar.
- Sonraki aşamalar: Aşama 2 denge/borç kuralları, Aşama 3 Sahibinden ilanları + sözleşme derinleştirme, Aşama 4 müdür/roller, Aşama 5 yaşam/e-Devlet/araçlar. Uygulama adları ve ikonları kullanıcı isteğiyle sonra revize edilecek; mantık değişmeyecek.

### Denge ve borç kuralları (Aşama 2)
- **Fırın borcu:** `Assets`: `liability.bakeryPayable`; `bakery.json → creditLimitKurus = 340000` (₺3.400). `BakeryEngine` her sabah eksik stoğu hesaplar; borç limiti dolduysa teslim etmez ve `bakery_credit_limit` uyarısı verir, limit azsa `creditLeft ~/ unitPriceKurus` kadar kısmi teslim eder (`bakery_credit_limited`). Bedel `ExpenseEngine` ödeme listesinde 'Fırın ödemesi' olarak kasadan ödenir; ödenince teslimat yeniden başlar.
- **Gecikme:** `ExpenseEngine` ödeme gününde (date.day >= payDay) ödenemeyen maaş/kira/fatura/diğer/fırın borcu için `ExpenseEngine.overdueDailyPenaltyBps = 25` (günlük %0,25) tazminatı `expense.fees` / `liability.otherPayable` yazar; `FinanceState.overduePayableDays` artar, ilk günde kredi notu −10, `BankMath.creditScoreTarget` her gecikme günü için −6 (en fazla −180) uygular. Ödenmemiş borç yoksa sayaç sıfırlanır. Ödenmeyen maaş her gün çalışan memnuniyeti/sadakati −2 ve `NpcEvents.wagesUnpaid` (3 günde bir “Maaşını ödemedin.”, önem 90, ilişki −4, güven −5, sadakat −4) doğurur.
- **İflas:** `FinanceEngine._updateDistress`: `netAssets < 0 && overduePayableDays > 0` iken `distressDays` artar, aksi halde sıfırlanır. 3. gün “İflas riski”, 6. gün “İflas riski büyüyor”, 10. günde `FinanceState.bankrupt = true` + “İşletme iflas etti” (target `saves`). İflas eden kayıtta `DailySimulation.advance` `GameException` fırlatır; `HomeShell._advance` engeller ve ana ekran/Bankacılık ekranı uyarı gösterir; Ayarlar’dan yeni oyun başlatılabilir.
- Testler: `test/domain/balance_rules_test.dart` (fırın limite takılma/kısmi teslim, ödeme günü fırın ödemesi, gecikme tazminatı + maaş memnuniyet/hafıza + kredi notu, 3/6/10 gün iflas ve 30 gün sağlıklı oyun), widget testinde iflas ekranı.

## Kayıt
- Hive CE; `slot_<id>` kutularında `head`, `backup` ve `journal_<revision>`.
- Commit sırası: journal → backup → head. `head` kontrol toplamı ve şema doğrulaması ile yüklenir; bozuksa `backup`'a dönülür.
- Kayıt yuvası 3 tanedir; her gün ilerletme ve her komut otomatik kaydedilir.
