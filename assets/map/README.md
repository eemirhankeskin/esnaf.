# İstanbul (Kadıköy) Harita Verisi

`kadikoy_map.json.gz` Kadıköy ilçesinin OpenStreetMap verisinden üretilmiş, gzip ile sıkıştırılmış ayrıntılı çevrimdışı vektör haritasıdır (~1,2 MB).

- Kaynak: OpenStreetMap (Kadıköy ilçe sınırı + Overpass API bina/yol/POI verileri)
- Lisans: © OpenStreetMap contributors, ODbL 1.0 — https://www.openstreetmap.org/copyright
- Uygulama içinde Harita ekranında atıf gösterilir.
- Uydu görüntüsü değildir; renkli vektör haritadır.
- Binalar Kadıköy sınırı içindeki gerçek OSM ayak izleridir: 20.090 bina poligonu (113.874 nokta; 6 ondalık koordinat, en az 8 m², kapalı halkalar tekilleştirilmiş).
- Her binanın `buildingMeta` karşılığı `[osmId, ad, osmTuru, alanM2, adres, katSayisi]` biçimindedir. Haritadaki her bina seçilebilir, satın alınabilir ve en yüksek yakınlaştırmada tür ikonuyla gösterilir.
- Yollar 7.728 ayrıntılı OSM yolu/patikasıdır (57.107 nokta); 6 sınıf: 0 motorway/trunk, 1 primary, 2 secondary, 3 tertiary, 4 residential/living_street/service/pedestrian, 5 footway/steps/path/cycleway/track/busway. İlçe sınırı dışına taşan yol parçaları kırpılmıştır.
- POI'ler `pois` dizisinde `[lon, lat, kategori, ad]` biçimindedir (4.977 nokta; Kadıköy sınırı içindekiler).
- `buildings` her bina için düz `[lon, lat, lon, lat, ...]` dizisi; `roads` her yol için `{ "c": sınıf, "p": [lon, lat, ...] }` biçimindedir.
- Harita sınırları Kadıköy ilçe poligonunun kutusudur (`bounds`: 29.01484, 40.94997, 29.11123, 41.0123). Uygulama en yüksek yakınlaştırmada OpenStreetMap zoom 19 seviyesine (20 m / 50 ft ölçek çubuğu, ~0,225 m/piksel, ilçe görünümüne göre ~92×) ulaşır.

`route_graph.json` aynı OSM yol verisinden üretilen rota grafiğidir: 40.201 düğüm, 47.641 kenar (~1,4 MB). 72 eski oyun binasının tamamına rota bulunabilmesi için altı pilot ilçeyi kapsamaya devam eder; Kadıköy içindeki rota ve tüm harita binaları bu grafik üzerinden hesaplanır.
