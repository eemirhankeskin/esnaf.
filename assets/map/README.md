# İstanbul Harita Verisi

`istanbul_map.json.gz` pilot ilçelerin (Kadıköy, Üsküdar, Beşiktaş, Şişli, Fatih, Ataşehir) OpenStreetMap verisinden üretilmiş, gzip ile sıkıştırılmış ayrıntılı çevrimdışı vektör haritasıdır (~5,0 MB).

- Kaynak: OpenStreetMap (ilçe sınırları + Overpass API bina/yol/POI verileri)
- Lisans: © OpenStreetMap contributors, ODbL 1.0 — https://www.openstreetmap.org/copyright
- Uygulama içinde Harita ekranında atıf gösterilir.
- Uydu görüntüsü değildir; renkli vektör haritadır.
- Binalar gerçek OSM ayak izleridir: 121.993 bina poligonu (6 ondalık koordinat, en az 8 m², kapalı halkalar tekilleştirilmiş).
- Yollar 37.011 ayrıntılı OSM yolu/patikasıdır; 6 sınıf: 0 motorway/trunk, 1 primary, 2 secondary, 3 tertiary, 4 residential/living_street/service/pedestrian, 5 footway/steps/path/cycleway/track/busway.
- POI'ler `pois` dizisinde `[lon, lat, kategori, ad]` biçimindedir (~23,9 bin nokta).
- `buildings` her bina için düz `[lon, lat, lon, lat, ...]` dizisi; `roads` her yol için `{ "c": sınıf, "p": [lon, lat, ...] }` biçimindedir.
- Uygulama en yüksek yakınlaştırmada OpenStreetMap zoom 19 seviyesine (20 m / 50 ft ölçek çubuğu, ~0,225 m/piksel) ulaşır.

`route_graph.json` aynı OSM yol verisinden üretilen rota grafiğidir: 40.201 düğüm, 47.641 kenar (~1,4 MB). Yolların kesişimleri bölünerek en büyük bağlantılı ağ çıkarılmıştır; uygulama içinde A* ile en kısa yol bulunur ve haritada gerçek yol geometrisi üzerinde çizilir.
