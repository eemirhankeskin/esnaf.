import 'package:flutter/material.dart';

enum OsBadgeKind { none, whatsapp, mail, bank }

/// Telefon OS'undaki bir uygulama tanımı. Ad, ikon ve renk revizyonları yalnızca burada yapılır.
class OsAppDef {
  const OsAppDef({
    required this.id,
    required this.title,
    required this.icon,
    required this.foreground,
    required this.background,
    this.badge = OsBadgeKind.none,
    this.dock = false,
    this.system = false,
    this.category = 'Yaşam',
    this.description = '',
    this.priceKurus = 0,
  });

  final String id;
  final String title;
  final IconData icon;
  final Color foreground;
  final Color background;
  final OsBadgeKind badge;
  final bool dock;

  /// Sistem uygulamaları AppMarket'ten kaldırılamaz.
  final bool system;
  final String category;
  final String description;

  /// Şu an tüm uygulamalar ücretsizdir; ileride ücretli uygulamalar için altyapı.
  final int priceKurus;
}

const osDockApps = <OsAppDef>[
  OsAppDef(id: 'phone', title: 'Telefon', icon: Icons.phone_rounded, foreground: Color(0xFF2BB24C), background: Color(0xFFE3F8E9), dock: true, system: true, category: 'Sistem', description: 'Kişiler, aramalar ve “Şu konuda konuş” kısayolları.'),
  OsAppDef(id: 'safari', title: 'Safari', icon: Icons.explore_rounded, foreground: Color(0xFF1E88E5), background: Color(0xFFE1F0FF), dock: true, system: true, category: 'Sistem', description: 'booge.com arama motoru ve oyun içi sayfalar.'),
  OsAppDef(id: 'mail', title: 'Mail', icon: Icons.mail_rounded, foreground: Color(0xFF2F6FED), background: Color(0xFFE1ECFF), badge: OsBadgeKind.mail, dock: true, system: true, category: 'Sistem', description: 'Bildirimler, ödemeler ve resmi yazışmalar.'),
  OsAppDef(id: 'settings', title: 'Ayarlar', icon: Icons.settings_rounded, foreground: Color(0xFF6F7886), background: Color(0xFFE9EEF6), dock: true, system: true, category: 'Sistem', description: 'Duvar kâğıdı, kayıtlar ve oyun ayarları.'),
];

const osCatalogApps = <OsAppDef>[
  // Sistem uygulamaları
  OsAppDef(id: 'appmarket', title: 'AppMarket', icon: Icons.storefront_rounded, foreground: Color(0xFF6C4CF5), background: Color(0xFFEDE9FF), system: true, category: 'Sistem', description: 'Uygulama ve widget indir; yüklü olanları yönet.'),
  OsAppDef(id: 'kamera', title: 'Kamera', icon: Icons.camera_alt_rounded, foreground: Color(0xFF3A3A3C), background: Color(0xFFEFEEF1), system: true, category: 'Sistem', description: 'Dükkân, vitrin ve sokak fotoğrafları çek.'),
  OsAppDef(id: 'takvim', title: 'Takvim', icon: Icons.calendar_today_rounded, foreground: Color(0xFFD93025), background: Color(0xFFFFE7E5), system: true, category: 'Sistem', description: 'Ödeme günleri, taksitler, doğum günleri ve notlar.'),
  OsAppDef(id: 'notlar', title: 'Notlar', icon: Icons.sticky_note_2_rounded, foreground: Color(0xFF9A7400), background: Color(0xFFFFF4CC), system: true, category: 'Sistem', description: 'Alışveriş listeleri ve hatırlatmalar.'),
  OsAppDef(id: 'borsa', title: 'Borsa', icon: Icons.show_chart_rounded, foreground: Color(0xFF1C1C1E), background: Color(0xFFEDEFF3), system: true, category: 'Finans', description: 'Hisse senetleri, portföy, temettü ve piyasa.'),
  OsAppDef(id: 'saglik', title: 'Sağlık', icon: Icons.favorite_rounded, foreground: Color(0xFFD64569), background: Color(0xFFFFE5EC), system: true, category: 'Sistem', description: 'Uyku ve dinlenme; diğer sağlık özellikleri yakında.'),
  // İndirilebilir uygulamalar
  OsAppDef(id: 'network', title: 'NetWork.', icon: Icons.work_rounded, foreground: Color(0xFF0A66C2), background: Color(0xFFE1EEFA), category: 'İş & Kariyer', description: 'Profil oluştur, iş ilanlarını keşfet ve başvur.'),
  OsAppDef(id: 'whatsapp', title: 'WhattApp', icon: Icons.chat_bubble_rounded, foreground: Color(0xFF159A57), background: Color(0xFFDDF6E8), badge: OsBadgeKind.whatsapp, category: 'Sosyal', description: 'Aile, arkadaş, banka ve tedarikçilerle mesajlaş.'),
  OsAppDef(id: 'classifieds', title: 'Sahibi.com', icon: Icons.sell_rounded, foreground: Color(0xFF4A3800), background: Color(0xFFFFD84D), category: 'Yaşam', description: 'Dükkân, kiralık/satılık ilanları ve teklifler.'),
  OsAppDef(id: 'bank_tarim', title: 'Tarım Bankası', icon: Icons.account_balance_rounded, foreground: Color(0xFFD64545), background: Color(0xFFFBE5E7), badge: OsBadgeKind.bank, category: 'Finans', description: 'Geleneksel bankacılık, kredi, mevduat ve kartlar.'),
  OsAppDef(id: 'bank_netpara', title: 'NetPara', icon: Icons.account_balance_wallet_rounded, foreground: Color(0xFF146EF5), background: Color(0xFFE1ECFF), badge: OsBadgeKind.bank, category: 'Finans', description: 'Dijital bankacılık, hızlı kredi ve POS.'),
  OsAppDef(id: 'bank_emek', title: 'Emek Bankası', icon: Icons.savings_rounded, foreground: Color(0xFF7A1F2B), background: Color(0xFFF7E3E6), badge: OsBadgeKind.bank, category: 'Finans', description: 'Kurumsal bankacılık ve esnek kredi çözümleri.'),
  OsAppDef(id: 'tube', title: 'Tube', icon: Icons.play_circle_fill_rounded, foreground: Color(0xFFE50914), background: Color(0xFFFFE8EC), category: 'Eğlence', description: 'Video akışı; reklam izle, reklam geliri kazan.'),
  OsAppDef(id: 'garage', title: 'Garaj', icon: Icons.garage_rounded, foreground: Color(0xFFB85A16), background: Color(0xFFFFEBDD), category: 'Yaşam', description: 'Araç al-sat, bakım ve oto galeri yönetimi.'),
  OsAppDef(id: 'company', title: 'Şirketim', icon: Icons.apartment_rounded, foreground: Color(0xFF5B5BD6), background: Color(0xFFE7E7FB), category: 'İş & Kariyer', description: 'Şirket kur, işletmeni ve modüllerini yönet.'),
  OsAppDef(id: 'market', title: 'Pazar', icon: Icons.storefront_rounded, foreground: Color(0xFFD97A0B), background: Color(0xFFFDF0DC), category: 'İş & Kariyer', description: 'Tedarikçi siparişleri, stok ve fiyat yönetimi.'),
  OsAppDef(id: 'employees', title: 'Çalışanlar', icon: Icons.badge_rounded, foreground: Color(0xFF8E44AD), background: Color(0xFFF3E6FA), category: 'İş & Kariyer', description: 'Personel al, maaş ve moral yönet.'),
  OsAppDef(id: 'life', title: 'Yaşam', icon: Icons.favorite_rounded, foreground: Color(0xFFD14D8E), background: Color(0xFFFBE4F1), category: 'Yaşam', description: 'Enerji, moral, zaman blokları ve yakınların.'),
  OsAppDef(id: 'edevlet', title: 'e-Devlet', icon: Icons.verified_user_rounded, foreground: Color(0xFF2B5F9E), background: Color(0xFFE3EDF9), category: 'Sistem', description: 'Şirket kaydı, tapu ve resmi bilgiler.'),
  OsAppDef(id: 'harita', title: 'Harita', icon: Icons.map_rounded, foreground: Color(0xFF1C8F7A), background: Color(0xFFDFF5EF), category: 'Yaşam', description: 'Gerçek yollu çevrimdışı Kadıköy haritası; tüm binalar seçilebilir ve satın alınabilir.'),
  OsAppDef(id: 'isim', title: 'İşim', icon: Icons.work_history_rounded, foreground: Color(0xFF0F766E), background: Color(0xFFDDF5F0), category: 'İş & Kariyer', description: 'Çalıştığın işin maaşı, çalışma saatleri, izin ve talepleri.'),
  OsAppDef(id: 'istanbulkart', title: 'İstanbulkart', icon: Icons.directions_transit_rounded, foreground: Color(0xFFC62828), background: Color(0xFFFFE5E5), category: 'Yaşam', description: 'Bakiye yükle, abonman al ve toplu taşımayla hedefine git.'),
  OsAppDef(id: 'taksigo', title: 'TaksiGO', icon: Icons.local_taxi_rounded, foreground: Color(0xFF14171C), background: Color(0xFFFFE082), category: 'Yaşam', description: 'Hedefini seç, taksi çağır: daha hızlı ama km başına daha pahalı.'),
];

List<OsAppDef> get osAllApps => [...osDockApps, ...osCatalogApps];

OsAppDef? osAppById(String id) {
  for (final a in osAllApps) {
    if (a.id == id) return a;
  }
  return null;
}

/// Eski isim uyumluluğu.
const osPageApps = osCatalogApps;
