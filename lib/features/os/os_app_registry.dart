import 'package:flutter/material.dart';

enum OsBadgeKind { none, whatsapp, mail, bank }

/// Yeni telefon OS'undaki bir uygulama tanımı. Ad, ikon ve renk revizyonları yalnızca burada yapılır.
class OsAppDef {
  const OsAppDef({
    required this.id,
    required this.title,
    required this.icon,
    required this.foreground,
    required this.background,
    this.badge = OsBadgeKind.none,
    this.dock = false,
  });

  final String id;
  final String title;
  final IconData icon;
  final Color foreground;
  final Color background;
  final OsBadgeKind badge;
  final bool dock;
}

const osDockApps = <OsAppDef>[
  OsAppDef(id: 'phone', title: 'Telefon', icon: Icons.phone_rounded, foreground: Color(0xFF2BB24C), background: Color(0xFFE3F8E9), dock: true),
  OsAppDef(id: 'safari', title: 'Safari', icon: Icons.explore_rounded, foreground: Color(0xFF1E88E5), background: Color(0xFFE1F0FF), dock: true),
  OsAppDef(id: 'mail', title: 'Mail', icon: Icons.mail_rounded, foreground: Color(0xFF2F6FED), background: Color(0xFFE1ECFF), badge: OsBadgeKind.mail, dock: true),
  OsAppDef(id: 'settings', title: 'Ayarlar', icon: Icons.settings_rounded, foreground: Color(0xFF6F7886), background: Color(0xFFE9EEF6), dock: true),
];

const osPageApps = <OsAppDef>[
  // 1. sayfa
  OsAppDef(id: 'whatsapp', title: 'WhattApp', icon: Icons.chat_bubble_rounded, foreground: Color(0xFF159A57), background: Color(0xFFDDF6E8), badge: OsBadgeKind.whatsapp),
  OsAppDef(id: 'classifieds', title: 'Sahibi.com', icon: Icons.sell_rounded, foreground: Color(0xFF4A3800), background: Color(0xFFFFD84D)),
  OsAppDef(id: 'bank_tarim', title: 'Tarım Bankası', icon: Icons.account_balance_rounded, foreground: Color(0xFFD64545), background: Color(0xFFFBE5E7), badge: OsBadgeKind.bank),
  OsAppDef(id: 'bank_netpara', title: 'NetPara', icon: Icons.account_balance_wallet_rounded, foreground: Color(0xFF146EF5), background: Color(0xFFE1ECFF), badge: OsBadgeKind.bank),
  OsAppDef(id: 'bank_emek', title: 'Emek Bankası', icon: Icons.savings_rounded, foreground: Color(0xFF7A1F2B), background: Color(0xFFF7E3E6), badge: OsBadgeKind.bank),
  OsAppDef(id: 'borsa', title: 'Borsa', icon: Icons.show_chart_rounded, foreground: Color(0xFF1C1C1E), background: Color(0xFFEDEFF3)),
  OsAppDef(id: 'kamera', title: 'Kamera', icon: Icons.camera_alt_rounded, foreground: Color(0xFF3A3A3C), background: Color(0xFFEFEEF1)),
  OsAppDef(id: 'notlar', title: 'Notlar', icon: Icons.sticky_note_2_rounded, foreground: Color(0xFF9A7400), background: Color(0xFFFFF4CC)),
  // 2. sayfa
  OsAppDef(id: 'takvim', title: 'Takvim', icon: Icons.calendar_today_rounded, foreground: Color(0xFFD93025), background: Color(0xFFFFE7E5)),
  OsAppDef(id: 'company', title: 'Şirketim', icon: Icons.apartment_rounded, foreground: Color(0xFF5B5BD6), background: Color(0xFFE7E7FB)),
  OsAppDef(id: 'market', title: 'Pazar', icon: Icons.storefront_rounded, foreground: Color(0xFFD97A0B), background: Color(0xFFFDF0DC)),
  OsAppDef(id: 'employees', title: 'Çalışanlar', icon: Icons.badge_rounded, foreground: Color(0xFF8E44AD), background: Color(0xFFF3E6FA)),
  OsAppDef(id: 'life', title: 'Yaşam', icon: Icons.favorite_rounded, foreground: Color(0xFFD14D8E), background: Color(0xFFFBE4F1)),
  OsAppDef(id: 'edevlet', title: 'e-Devlet', icon: Icons.verified_user_rounded, foreground: Color(0xFF2B5F9E), background: Color(0xFFE3EDF9)),
  OsAppDef(id: 'tube', title: 'Tube', icon: Icons.play_circle_fill_rounded, foreground: Color(0xFFE50914), background: Color(0xFFFFE8EC)),
  OsAppDef(id: 'garage', title: 'Garaj', icon: Icons.garage_rounded, foreground: Color(0xFFB85A16), background: Color(0xFFFFEBDD)),
];

OsAppDef? osAppById(String id) {
  for (final a in osDockApps) {
    if (a.id == id) return a;
  }
  for (final a in osPageApps) {
    if (a.id == id) return a;
  }
  return null;
}

/// Ana ekran sayfaları: her sayfada 4 sütun x 3 satır uygulama alanı vardır.
/// 1. sayfada "Devam Et" 2x2, 2. sayfada hava durumu 2x2 widget'ı yer alır.
const osHomePages = <List<OsAppDef>>[
  [
    OsAppDef(id: 'whatsapp', title: 'WhattApp', icon: Icons.chat_bubble_rounded, foreground: Color(0xFF159A57), background: Color(0xFFDDF6E8), badge: OsBadgeKind.whatsapp),
    OsAppDef(id: 'classifieds', title: 'Sahibi.com', icon: Icons.sell_rounded, foreground: Color(0xFF4A3800), background: Color(0xFFFFD84D)),
    OsAppDef(id: 'bank_tarim', title: 'Tarım Bankası', icon: Icons.account_balance_rounded, foreground: Color(0xFFD64545), background: Color(0xFFFBE5E7), badge: OsBadgeKind.bank),
    OsAppDef(id: 'bank_netpara', title: 'NetPara', icon: Icons.account_balance_wallet_rounded, foreground: Color(0xFF146EF5), background: Color(0xFFE1ECFF), badge: OsBadgeKind.bank),
    OsAppDef(id: 'bank_emek', title: 'Emek Bankası', icon: Icons.savings_rounded, foreground: Color(0xFF7A1F2B), background: Color(0xFFF7E3E6), badge: OsBadgeKind.bank),
    OsAppDef(id: 'borsa', title: 'Borsa', icon: Icons.show_chart_rounded, foreground: Color(0xFF1C1C1E), background: Color(0xFFEDEFF3)),
    OsAppDef(id: 'kamera', title: 'Kamera', icon: Icons.camera_alt_rounded, foreground: Color(0xFF3A3A3C), background: Color(0xFFEFEEF1)),
    OsAppDef(id: 'notlar', title: 'Notlar', icon: Icons.sticky_note_2_rounded, foreground: Color(0xFF9A7400), background: Color(0xFFFFF4CC)),
  ],
  [
    OsAppDef(id: 'takvim', title: 'Takvim', icon: Icons.calendar_today_rounded, foreground: Color(0xFFD93025), background: Color(0xFFFFE7E5)),
    OsAppDef(id: 'company', title: 'Şirketim', icon: Icons.apartment_rounded, foreground: Color(0xFF5B5BD6), background: Color(0xFFE7E7FB)),
    OsAppDef(id: 'market', title: 'Pazar', icon: Icons.storefront_rounded, foreground: Color(0xFFD97A0B), background: Color(0xFFFDF0DC)),
    OsAppDef(id: 'employees', title: 'Çalışanlar', icon: Icons.badge_rounded, foreground: Color(0xFF8E44AD), background: Color(0xFFF3E6FA)),
    OsAppDef(id: 'life', title: 'Yaşam', icon: Icons.favorite_rounded, foreground: Color(0xFFD14D8E), background: Color(0xFFFBE4F1)),
    OsAppDef(id: 'edevlet', title: 'e-Devlet', icon: Icons.verified_user_rounded, foreground: Color(0xFF2B5F9E), background: Color(0xFFE3EDF9)),
    OsAppDef(id: 'tube', title: 'Tube', icon: Icons.play_circle_fill_rounded, foreground: Color(0xFFE50914), background: Color(0xFFFFE8EC)),
    OsAppDef(id: 'garage', title: 'Garaj', icon: Icons.garage_rounded, foreground: Color(0xFFB85A16), background: Color(0xFFFFEBDD)),
  ],
];
