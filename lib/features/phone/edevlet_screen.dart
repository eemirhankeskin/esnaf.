import 'package:flutter/material.dart';

import '../../application/session/game_session.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/finance/ledger.dart';
import '../shared/soft_widgets.dart';

/// e-Devlet uygulaması (ilk sürüm): şirket kaydı, tapu/mülk durumu, sözleşme özeti ve borç bilgisi.
/// İleride tapu devri, araç tescili, vergi gibi resmi işlemler buraya eklenecek.
class EDevletScreen extends StatelessWidget {
  const EDevletScreen({super.key, required this.session, required this.onOpenApp});

  final GameSession session;
  final ValueChanged<String> onOpenApp;

  @override
  Widget build(BuildContext context) {
    final s = session.state;
    final c = session.content;
    final clock = session.clock;
    final property = c.propertiesById[s.store.propertyId];
    final location = property == null ? null : c.locationsById[property.locationId];
    final lease = s.contracts.activeLease;
    final payables = LedgerMath.payables(s);

    return SubPageScaffold(
      embedded: true,
      hideHeader: true,
      title: 'e-Devlet',
      eyebrow: 'Resmî bilgi ve sorgular',
      trailing: const SoftPill('Bilgi'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SoftCard(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(color: const Color(0xFFE3EDF9), borderRadius: BorderRadius.circular(13)),
                      child: const Icon(Icons.verified_user_rounded, color: Color(0xFF2B5F9E), size: 20),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(child: Text('Şirket kaydı', style: AppText.cardTitle)),
                    const SoftPill.success('Aktif'),
                  ],
                ),
                const SizedBox(height: 6),
                ValueRow(label: 'Ticari unvan', value: s.company.name),
                ValueRow(label: 'İşletme türü', value: 'Şahıs işletmesi'),
                ValueRow(label: 'Kuruluş', value: clock.longDateForDayNumber(s.company.foundedDay)),
                ValueRow(label: 'Merkez adres', value: location?.name ?? s.store.name),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SoftCard(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(color: const Color(0xFFDDF5F0), borderRadius: BorderRadius.circular(13)),
                      child: const Icon(Icons.home_work_outlined, color: Color(0xFF0E8F7A), size: 20),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(child: Text('Tapu ve mülk durumu', style: AppText.cardTitle)),
                    SoftPill(lease == null && s.store.owned ? 'Malik' : 'Kiracı'),
                  ],
                ),
                const SizedBox(height: 6),
                ValueRow(label: 'Kullanımdaki mülk', value: property?.name ?? s.store.name),
                ValueRow(label: 'Konum', value: location?.name ?? '-'),
                if (s.store.owned)
                  const ValueRow(label: 'Kira yükümlülüğü', value: 'Yok (mülk sahibi)', valueColor: AppColors.success)
                else if (lease != null) ...[
                  ValueRow(label: 'Kiraya veren', value: lease.landlordName),
                  ValueRow(label: 'Sözleşme kirası', value: formatMoney(lease.monthlyRentKurus, whole: true)),
                ] else
                  const ValueRow(label: 'Aktif kira sözleşmesi', value: 'Kayıtlı değil', valueColor: AppColors.warning),
                const SizedBox(height: 8),
                SoftButton(
                  key: const Key('edevlet_contracts_button'),
                  label: 'Sözleşmeleri Aç',
                  icon: Icons.description_outlined,
                  dense: true,
                  variant: SoftButtonVariant.secondary,
                  onPressed: () => onOpenApp('classifieds'),
                  expand: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SoftCard(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Borç ve yükümlülük özeti', style: AppText.cardTitle),
                const SizedBox(height: 6),
                ValueRow(label: 'Ödenecekler (maaş, kira, fatura, fırın)', value: formatMoney(payables, whole: true), valueColor: payables > 0 ? AppColors.warning : null),
                ValueRow(label: 'Kredi anaparası', value: formatMoney(LedgerMath.loanPrincipal(s), whole: true)),
                ValueRow(label: 'Toplam borç', value: formatMoney(LedgerMath.totalLiabilities(s), whole: true), bold: true),
                const SizedBox(height: 2),
                const Text('Vergi, ceza ve resmi harç işlemleri sonraki sürümlerde e-Devlet’e eklenecek.', style: AppText.small),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SoftCard(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Yakında', style: AppText.cardTitle),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: const [
                    SoftPill.neutral('Tapu devri'),
                    SoftPill.neutral('Araç tescili'),
                    SoftPill.neutral('Vergi levhası'),
                    SoftPill.neutral('Ruhsat işlemleri'),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
