import 'package:flutter/material.dart';

import '../../application/session/game_session.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/engine/market_math.dart';

/// iOS Safari benzeri oyun içi tarayıcı: adres çubuğu, başlangıç sayfası ve
/// ekonomi haberleri / piyasa / rakipler / hava durumu gibi yerel sayfalar.
class SafariAppScreen extends StatefulWidget {
  const SafariAppScreen({super.key, required this.session, required this.onOpenApp});

  final GameSession session;
  final ValueChanged<String> onOpenApp;

  @override
  State<SafariAppScreen> createState() => _SafariAppScreenState();
}

class _SafariAppScreenState extends State<SafariAppScreen> {
  String? _page;

  static const _pages = <String, String>{
    'haberler': 'esnaf.web/haberler',
    'piyasa': 'esnaf.web/piyasa',
    'rakipler': 'esnaf.web/rakipler',
    'hava': 'esnaf.web/hava',
    'edevlet': 'turkiye.gov.tr',
  };

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final state = session.state;
    final content = session.content;

    return Column(
      children: [
        Container(
          color: const Color(0xFFF2F3F7),
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
          child: Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), boxShadow: const [BoxShadow(color: Color(0x14506B8F), blurRadius: 8, offset: Offset(0, 3))]),
            child: Row(
              children: [
                if (_page != null)
                  GestureDetector(
                    key: const Key('safari_back_page'),
                    onTap: () => setState(() => _page = null),
                    child: const Padding(
                      padding: EdgeInsets.only(right: 8),
                      child: Icon(Icons.chevron_left_rounded, size: 22, color: AppColors.primary),
                    ),
                  )
                else
                  const Padding(
                    padding: EdgeInsets.only(right: 8),
                    child: Icon(Icons.lock_outline_rounded, size: 15, color: AppColors.textSecondary),
                  ),
                Expanded(
                  child: Text(
                    _page == null ? 'esnaf.web' : (_pages[_page] ?? 'esnaf.web'),
                    style: AppText.small.copyWith(color: AppColors.text, fontWeight: FontWeight.w600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(width: 16),
                const Icon(Icons.refresh_rounded, size: 16, color: AppColors.textMuted),
              ],
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 30),
            children: _page == null ? _homePage() : _pageContent(_page!, session, state, content),
          ),
        ),
      ],
    );
  }

  List<Widget> _homePage() {
    const tiles = <(String, String, IconData, Color)>[
      ('haberler', 'Ekonomi Haberleri', Icons.newspaper_rounded, Color(0xFFD9565F)),
      ('piyasa', 'Piyasa Endeksleri', Icons.show_chart_rounded, Color(0xFF0E8F7A)),
      ('rakipler', 'Rakipler', Icons.storefront_rounded, Color(0xFFD97A0B)),
      ('hava', 'Hava Durumu', Icons.wb_cloudy_rounded, Color(0xFF1E88E5)),
      ('edevlet', 'e-Devlet', Icons.verified_user_rounded, Color(0xFF2B5F9E)),
    ];
    return [
      Row(
        children: [
          const Expanded(child: Text('Sık Kullanılanlar', style: AppText.cardTitle)),
          Text('Yerel ağ · çevrimdışı', style: AppText.small.copyWith(color: AppColors.textMuted)),
        ],
      ),
      const SizedBox(height: 12),
      GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: tiles.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 10, mainAxisSpacing: 10, mainAxisExtent: 92),
        itemBuilder: (context, index) {
          final tile = tiles[index];
          return InkWell(
            key: Key('safari_tile_${tile.$1}'),
            borderRadius: BorderRadius.circular(16),
            onTap: () => setState(() => _page = tile.$1),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: const [BoxShadow(color: Color(0x12506B8F), blurRadius: 12, offset: Offset(0, 5))]),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(color: tile.$4.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(11)),
                    child: Icon(tile.$3, size: 19, color: tile.$4),
                  ),
                  const Spacer(),
                  Text(tile.$2, style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          );
        },
      ),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(16)),
        child: Text(
          'Bu tarayıcı oyun dünyasının yerel sayfalarını gösterir; internet bağlantısı kullanmaz. '
          'Haberler ve endeksler oyun ekonomisinden, rakipler ve hava durumu oyun içeriğinden gelir.',
          style: AppText.small.copyWith(height: 1.4),
        ),
      ),
    ];
  }

  List<Widget> _pageContent(String page, GameSession session, dynamic state, dynamic content) {
    switch (page) {
      case 'haberler':
        final rate = (state.economy.policyRateBps as int) / 100;
        final inflation = (state.economy.monthlyInflationBps as int) / 100;
        final confidence = state.economy.consumerConfidence as int;
        final economyNews = state.inbox.where((m) => m.category == 'ekonomi').take(4).toList();
        return [
          const Text('Ekonomi Haberleri', style: AppText.title),
          const SizedBox(height: 4),
          Text(session.clock.longDate(session.clock.dateForUpcoming(state.day)), style: AppText.small),
          const SizedBox(height: 12),
          _SafariCard(title: 'Merkez Bankası politikayı ${inflation >= 2.0 ? 'sıkı' : 'temkinli'} tutuyor', body: 'Politika faizi %${rate.toStringAsFixed(2).replaceAll('.', ',')}; aylık enflasyon %${inflation.toStringAsFixed(2).replaceAll('.', ',')}. Piyasa aktörleri önümüzdeki dönemde talebin ${confidence >= 55 ? 'canlı' : 'temkinli'} kalacağını bekliyor.'),
          if (economyNews.isEmpty) ...[
            const SizedBox(height: 10),
            const _SafariCard(title: 'Piyasalarda sakin bir gün', body: 'Öne çıkan yeni bir ekonomik gelişme yok. Endeksler normal seyrinde.'),
          ] else
            for (final m in economyNews) ...[
              const SizedBox(height: 10),
              _SafariCard(title: m.title, body: m.body),
            ],
        ];
      case 'piyasa':
        final e = state.economy;
        final fx = (e.fxMicros as int) / 1000000;
        return [
          const Text('Piyasa Endeksleri', style: AppText.title),
          const SizedBox(height: 12),
          _MetricRow(label: 'Politika faizi', value: '%${((e.policyRateBps as int) / 100).toStringAsFixed(2).replaceAll('.', ',')}'),
          _MetricRow(label: 'Aylık enflasyon', value: '%${((e.monthlyInflationBps as int) / 100).toStringAsFixed(2).replaceAll('.', ',')}'),
          _MetricRow(label: 'Dolar / TL', value: '₺${fx.toStringAsFixed(2).replaceAll('.', ',')}'),
          _MetricRow(label: 'Tüketici güveni', value: '${e.consumerConfidence} / 100'),
          _MetricRow(label: 'İşsizlik', value: '%${((e.unemploymentBps as int) / 100).toStringAsFixed(1).replaceAll('.', ',')}'),
          _MetricRow(label: 'Büyüme', value: '%${((e.gdpGrowthBps as int) / 100).toStringAsFixed(1).replaceAll('.', ',')}'),
          _MetricRow(label: 'Tedarikçi maliyet endeksi', value: ((e.supplierCostIndexMicros as int) / 1000000).toStringAsFixed(3).replaceAll('.', ',')),
          _MetricRow(label: 'Talep endeksi', value: ((e.demandIndexMicros as int) / 1000000).toStringAsFixed(3).replaceAll('.', ',')),
        ];
      case 'rakipler':
        final ourPrice = MarketMath.priceIndexBps(state, content);
        return [
          const Text('Rakipler', style: AppText.title),
          const SizedBox(height: 4),
          Text('Bizim fiyat endeksimiz: %${(ourPrice / 100).toStringAsFixed(1).replaceAll('.', ',')}', style: AppText.small),
          const SizedBox(height: 12),
          for (final c in content.competitors) ...[
            _SafariCard(
              title: c.name,
              body: 'Kalite ${c.qualityIndex}/100 · Fiyat endeksi ${(c.priceIndexMicros / 10000).toStringAsFixed(1).replaceAll('.', ',')}% · '
                  '${c.priceIndexMicros > ourPrice ? 'Bizden pahalı' : 'Bizden ucuz'}',
            ),
            const SizedBox(height: 10),
          ],
        ];
      case 'hava':
        final date = session.clock.dateForUpcoming(state.day);
        final String desc;
        final String temp;
        if (date.month == 12 || date.month <= 2) {
          desc = 'Soğuk ve yağışlı';
          temp = '4° / 9°';
        } else if (date.month <= 5) {
          desc = 'Ilık ve parçalı bulutlu';
          temp = '11° / 19°';
        } else if (date.month <= 8) {
          desc = 'Sıcak ve güneşli';
          temp = '22° / 31°';
        } else {
          desc = 'Serin ve rüzgârlı';
          temp = '12° / 20°';
        }
        return [
          const Text('Hava Durumu', style: AppText.title),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: const Color(0xFFE1F0FF), borderRadius: BorderRadius.circular(18)),
            child: Column(
              children: [
                const Icon(Icons.wb_cloudy_rounded, size: 46, color: Color(0xFF1E88E5)),
                const SizedBox(height: 8),
                Text(session.clock.dayWithWeekday(date), style: AppText.bodyStrong),
                const SizedBox(height: 4),
                Text(desc, style: AppText.meta),
                const SizedBox(height: 4),
                Text(temp, style: AppText.numberCard),
              ],
            ),
          ),
          const SizedBox(height: 10),
          const Text('Hava durumu müşteri trafiğini ve mevsimsel ürün talebini etkiler.', style: AppText.small),
        ];
      case 'edevlet':
        return [
          const Text('e-Devlet', style: AppText.title),
          const SizedBox(height: 12),
          const _SafariCard(title: 'Resmî işlemler', body: 'Şirket kaydı, tapu ve mülk durumu, sözleşme özeti ve borç bilgileri e-Devlet uygulamasında.'),
          const SizedBox(height: 12),
          SoftLinkButton(
            key: const Key('safari_open_edevlet'),
            label: 'e-Devlet Uygulamasını Aç',
            onTap: () => widget.onOpenApp('edevlet'),
          ),
        ];
      default:
        return [];
    }
  }
}

class _SafariCard extends StatelessWidget {
  const _SafariCard({required this.title, required this.body});
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: const [BoxShadow(color: Color(0x10506B8F), blurRadius: 12, offset: Offset(0, 5))]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppText.bodyStrong),
          const SizedBox(height: 4),
          Text(body, style: AppText.small.copyWith(height: 1.4)),
        ],
      ),
    );
  }
}

class _MetricRow extends StatelessWidget {
  const _MetricRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          Expanded(child: Text(label, style: AppText.body)),
          Text(value, style: AppText.bodyStrong),
        ],
      ),
    );
  }
}

class SoftLinkButton extends StatelessWidget {
  const SoftLinkButton({super.key, required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: onTap,
      icon: const Icon(Icons.open_in_new_rounded, size: 17),
      label: Text(label),
      style: FilledButton.styleFrom(
        backgroundColor: const Color(0xFF2B5F9E),
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}
