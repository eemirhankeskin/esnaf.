# İstanbul Harita Verisi

`istanbul_map.json` pilot ilçelerin (Kadıköy, Üsküdar, Beşiktaş, Şişli, Fatih, Ataşehir) OpenStreetMap verisinden sadeleştirilmiş çevrimdışı vektör haritasıdır.

- Kaynak: OpenStreetMap (Nominatim ilçe sınırları + Overpass API yol/bina/POI verileri)
- Lisans: © OpenStreetMap contributors, ODbL 1.0 — https://www.openstreetmap.org/copyright
- Uygulama içinde Harita ekranında atıf gösterilir.
- Uydu görüntüsü değildir; renkli vektör haritadır. Binalar oyun içinde pixel-art stile göre çizilir.

`route_graph.json` aynı OSM yol verisinden üretilen rota grafiğidir: 40.201 düğüm, 47.641 kenar (~1,4 MB). Yolların kesişimleri bölünerek en büyük bağlantılı ağ çıkarılmıştır; uygulama içinde A* ile en kısa yol bulunur ve haritada gerçek yol geometrisi üzerinde çizilir.
