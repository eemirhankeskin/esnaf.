# Banka logoları

Banka logoları kullanıcı tarafından gönderildiğinde bu klasöre eklenir ve `assets/data/banks.json`
içindeki ilgili bankaya `logoAsset` alanı yazılır; `BankLogo` bileşeni görseli otomatik kullanır.

Beklenen dosyalar:
- `bank_tarim.png` → Tarım Bankası (`logoAsset: "bankalar/bank_tarim.png"`)
- `bank_netpara.png` → NetPara (`logoAsset: "bankalar/bank_netpara.png"`)
- `bank_emek.png` → Emek Bankası (`logoAsset: "bankalar/bank_emek.png"`)

Kurallar:
- Orijinal PNG'nin şeffaf alfa kanalı aynen korunur; arka plan kaldırma çalıştırılmaz, yalnızca boş kenarlar kırpılır.
- Kare/daire görünüme sığacak şekilde ortalanır; `logoAsset` boş veya dosya yoksa özgün vektör amblem yedeği gösterilir.
