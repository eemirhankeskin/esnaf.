import 'package:flutter/material.dart';

/// Telefon ana ekranındaki rozetlerin hangi sayaçtan beslendiğini belirler.
enum PhoneBadgeKind { none, whatsapp, mail, bank }

/// Telefondaki bir uygulamanın kimliği, adı, ikonu ve rengi.
/// Ad ve ikon revizyonları yalnızca bu tanımlardan yapılır; ekran kodu değişmez.
class PhoneAppDef {
  const PhoneAppDef({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.foreground,
    required this.background,
    this.badge = PhoneBadgeKind.none,
    this.inDock = false,
    this.comingSoon = false,
  });

  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color foreground;
  final Color background;
  final PhoneBadgeKind badge;
  final bool inDock;
  final bool comingSoon;
}

const phoneApps = <PhoneAppDef>[
  PhoneAppDef(
    id: 'whatsapp',
    title: 'WhatsApp',
    subtitle: 'Sohbet ve mesajlar',
    icon: Icons.chat_bubble_rounded,
    foreground: Color(0xFF159A57),
    background: Color(0xFFDDF6E8),
    badge: PhoneBadgeKind.whatsapp,
    inDock: true,
  ),
  PhoneAppDef(
    id: 'mail',
    title: 'Mail',
    subtitle: 'Bildirimler ve raporlar',
    icon: Icons.mail_rounded,
    foreground: Color(0xFF2F6FED),
    background: Color(0xFFE1ECFF),
    badge: PhoneBadgeKind.mail,
  ),
  PhoneAppDef(
    id: 'bank',
    title: 'Bankacılık',
    subtitle: 'Hesaplar, kredi, mevduat',
    icon: Icons.account_balance_rounded,
    foreground: Color(0xFF0E8F7A),
    background: Color(0xFFDDF5F0),
    badge: PhoneBadgeKind.bank,
    inDock: true,
  ),
  PhoneAppDef(
    id: 'market',
    title: 'Pazar',
    subtitle: 'Ürünler, sipariş, fırın',
    icon: Icons.storefront_rounded,
    foreground: Color(0xFFD97A0B),
    background: Color(0xFFFDF0DC),
    inDock: true,
  ),
  PhoneAppDef(
    id: 'classifieds',
    title: 'Sahibinden',
    subtitle: 'Dükkân ve ilanlar',
    icon: Icons.sell_rounded,
    foreground: Color(0xFFD64545),
    background: Color(0xFFFBE5E7),
    inDock: true,
  ),
  PhoneAppDef(
    id: 'company',
    title: 'Şirketim',
    subtitle: 'Özet ve modüller',
    icon: Icons.apartment_rounded,
    foreground: Color(0xFF5B5BD6),
    background: Color(0xFFE7E7FB),
  ),
  PhoneAppDef(
    id: 'employees',
    title: 'Çalışanlar',
    subtitle: 'Ekip ve maaşlar',
    icon: Icons.badge_rounded,
    foreground: Color(0xFF8E44AD),
    background: Color(0xFFF3E6FA),
  ),
  PhoneAppDef(
    id: 'edevlet',
    title: 'e-Devlet',
    subtitle: 'Resmi bilgi ve sorgular',
    icon: Icons.verified_user_rounded,
    foreground: Color(0xFF2B5F9E),
    background: Color(0xFFE3EDF9),
  ),
  PhoneAppDef(
    id: 'life',
    title: 'Yaşam',
    subtitle: 'Günlük plan ve ilişkiler',
    icon: Icons.favorite_rounded,
    foreground: Color(0xFFD14D8E),
    background: Color(0xFFFBE4F1),
  ),
  PhoneAppDef(
    id: 'settings',
    title: 'Ayarlar',
    subtitle: 'Kayıtlar ve oturum',
    icon: Icons.settings_rounded,
    foreground: Color(0xFF6F7886),
    background: Color(0xFFE9EEF6),
  ),
];

PhoneAppDef phoneAppById(String id) => phoneApps.firstWhere((a) => a.id == id, orElse: () => phoneApps.first);

List<PhoneAppDef> get dockApps => phoneApps.where((a) => a.inDock).toList();
