import 'package:flutter/material.dart';

import '../../application/session/game_session.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/engine/market_math.dart';

/// iOS Safari benzeri oyun içi tarayıcı. Açılışta "booge" arama motoru (booge.com)
/// gelir; tüm sayfalar booge.com üzerinden yerel/çevrimdışı çalışır.
class SafariAppScreen extends StatefulWidget {
  const SafariAppScreen({super.key, required this.session, required this.onOpenApp});

  final GameSession session;
  final ValueChanged<String> onOpenApp;

  @override
  State<SafariAppScreen> createState() => _SafariAppScreenState();
}

class _SearchResult {
  const _SearchResult({required this.title, required this.url, required this.snippet, this.page, this.appId});
  final String title;
  final String url;
  final String snippet;
  final String? page;
  final String? appId;
}

class _SafariAppScreenState extends State<SafariAppScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _page = 'home';
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _search(String raw) {
    final q = raw.trim();
    if (q.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _query = q;
      _page = 'results';
    });
  }

  void _openPage(String page) {
    setState(() => _page = page);
  }

  void _goHome() {
    setState(() {
      _page = 'home';
      _searchCtrl.clear();
      _query = '';
    });
  }

  String get _address {
    if (_page == 'home') return 'booge.com';
    if (_page == 'results') return 'booge.com/ara?q=${Uri.encodeQueryComponent(_query)}';
    return 'booge.com/$_page';
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final state = session.state;
    final content = session.content;

    return Column(
      children: [
        // Tarayıcı adres çubuğu
        Container(
          color: const Color(0xFFF2F3F7),
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
          child: Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), boxShadow: const [BoxShadow(color: Color(0x14506B8F), blurRadius: 8, offset: Offset(0, 3))]),
            child: Row(
              children: [
                if (_page != 'home')
                  GestureDetector(
                    key: const Key('safari_back_page'),
                    onTap: _goHome,
                    child: const Padding(
                      padding: EdgeInsets.only(right: 6),
                      child: Icon(Icons.chevron_left_rounded, size: 22, color: AppColors.primary),
                    ),
                  )
                else
                  const Padding(
                    padding: EdgeInsets.only(right: 6),
                    child: Icon(Icons.lock_outline_rounded, size: 14, color: Color(0xFF34A853)),
                  ),
                Expanded(
                  child: Text(
                    _address,
                    key: const Key('safari_address'),
                    style: AppText.small.copyWith(color: AppColors.text, fontWeight: FontWeight.w600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.refresh_rounded, size: 16, color: AppColors.textMuted),
              ],
            ),
          ),
        ),
        Expanded(
          child: _page == 'home'
              ? _homePage(session, state, content)
              : _page == 'results'
                  ? _resultsPage(session, state)
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 30),
                      children: _pageContent(_page, session, state, content),
                    ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // booge ana sayfası
  // ---------------------------------------------------------------------------
  Widget _homePage(GameSession session, dynamic state, dynamic content) {
    const shortcuts = <(String, String, IconData, Color)>[
      ('haberler', 'Haberler', Icons.newspaper_rounded, Color(0xFFD9565F)),
      ('piyasa', 'Piyasa', Icons.show_chart_rounded, Color(0xFF0E8F7A)),
      ('rakipler', 'Rakipler', Icons.storefront_rounded, Color(0xFFD97A0B)),
      ('hava', 'Hava Durumu', Icons.wb_cloudy_rounded, Color(0xFF1E88E5)),
      ('edevlet', 'e-Devlet', Icons.verified_user_rounded, Color(0xFF2B5F9E)),
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 26, 16, 30),
      children: [
        Center(child: _BoogeLogo(key: const Key('booge_logo_home'), size: 46)),
        const SizedBox(height: 6),
        const Center(child: Text('oyun içi arama · çevrimdışı', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF8A94A6)))),
        const SizedBox(height: 22),
        _SearchBox(controller: _searchCtrl, onSubmitted: _search),
        const SizedBox(height: 24),
        Row(
          children: [
            const Expanded(child: Text('Sık Kullanılanlar', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.text))),
            Text('booge.com', style: AppText.small.copyWith(color: Color(0xFF4285F4), fontWeight: FontWeight.w700)),
          ],
        ),
        const SizedBox(height: 10),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: shortcuts.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 10, mainAxisSpacing: 10, mainAxisExtent: 108),
          itemBuilder: (context, index) {
            final tile = shortcuts[index];
            return InkWell(
              key: Key('safari_tile_${tile.$1}'),
              borderRadius: BorderRadius.circular(16),
              onTap: () => _openPage(tile.$1),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: const [BoxShadow(color: Color(0x12506B8F), blurRadius: 12, offset: Offset(0, 5))]),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(color: tile.$4.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(10)),
                      child: Icon(tile.$3, size: 18, color: tile.$4),
                    ),
                    const Spacer(),
                    Text(tile.$2, style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text('booge.com/${tile.$1}', style: const TextStyle(fontSize: 10, color: Color(0xFF8A94A6)), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.72), borderRadius: BorderRadius.circular(16)),
          child: const Text(
            'booge, oyun dünyasının yerel arama motorudur; internet bağlantısı kullanmaz. '
            'Ekonomi haberleri, piyasa endeksleri, rakipler ve hava durumu oyun içi verilerden üretilir.',
            style: TextStyle(fontSize: 12, height: 1.4, color: AppColors.textSecondary),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Arama sonuçları
  // ---------------------------------------------------------------------------
  List<_SearchResult> _resultsFor(String query, GameSession session, dynamic state) {
    final q = query.toLowerCase();
    final e = state.economy;
    final inflation = ((e.monthlyInflationBps as int) / 100).toStringAsFixed(2).replaceAll('.', ',');
    final fx = ((e.fxMicros as int) / 1000000).toStringAsFixed(2).replaceAll('.', ',');
    final results = <_SearchResult>[];
    bool has(List<String> keys) => keys.any(q.contains);

    if (has(['enflasyon', 'faiz', 'ekonomi', 'dolar', 'kur', 'piyasa', 'borsa', 'zam', 'maliyet'])) {
      results.add(_SearchResult(
        title: 'Piyasa Endeksleri',
        url: 'booge.com/piyasa',
        snippet: 'Aylık enflasyon %$inflation, dolar/TL ₺$fx. Politika faizi, güven endeksi ve talep göstergeleri.',
        page: 'piyasa',
      ));
      results.add(_SearchResult(
        title: 'Ekonomi Haberleri',
        url: 'booge.com/haberler',
        snippet: 'Merkez Bankası kararları, enflasyon ve piyasa yorumları.',
        page: 'haberler',
      ));
    }
    if (has(['rakip', 'market', 'fiyat', 'indirim', 'satış', 'satis'])) {
      results.add(_SearchResult(
        title: 'Rakipler ve Fiyatlar',
        url: 'booge.com/rakipler',
        snippet: 'Mahalledeki rakip marketlerin fiyat endeksi ve kalite puanları; bizim fiyat endeksimizle karşılaştırma.',
        page: 'rakipler',
      ));
    }
    if (has(['hava', 'sıcaklık', 'sicaklik', 'yağmur', 'yagmur', 'mevsim'])) {
      results.add(_SearchResult(
        title: 'Hava Durumu',
        url: 'booge.com/hava',
        snippet: 'Bugünün hava durumu ve müşteri trafiğine etkisi.',
        page: 'hava',
      ));
    }
    if (has(['devlet', 'tapu', 'şirket', 'sirket', 'vergi', 'borç', 'borc', 'sözleşme', 'sozlesme'])) {
      results.add(_SearchResult(
        title: 'e-Devlet İşlemleri',
        url: 'booge.com/edevlet',
        snippet: 'Şirket kaydı, tapu ve mülk durumu, sözleşme ve borç bilgileri.',
        page: 'edevlet',
      ));
    }
    if (has(['kira', 'ilan', 'dükkan', 'dukkan', 'dükkân', 'sahibi'])) {
      results.add(_SearchResult(
        title: 'Sahibi.com İlanları',
        url: 'sahibi.com',
        snippet: 'Kiralık ve satılık dükkân ilanları, favoriler ve mülk sahibiyle pazarlık.',
        appId: 'classifieds',
      ));
    }
    if (has(['whattapp', 'mesaj', 'sohbet', 'telefon', 'arama'])) {
      results.add(_SearchResult(
        title: 'WhattApp',
        url: 'whattapp.com',
        snippet: 'Kişilerle mesajlaşma ve hazır yanıtlar.',
        appId: 'whatsapp',
      ));
    }
    if (has(['banka', 'kredi', 'mevduat', 'iban', 'tarım', 'tarim', 'netpara', 'emek'])) {
      results.add(_SearchResult(
        title: 'Tarım Bankası',
        url: 'booge.com/banka',
        snippet: 'Hesap, IBAN ile para gönderme, kredi ve mevduat işlemleri.',
        appId: 'bank_tarim',
      ));
    }
    if (results.isEmpty) {
      results.addAll([
        _SearchResult(title: 'Ekonomi Haberleri', url: 'booge.com/haberler', snippet: 'Güncel ekonomi gelişmeleri.', page: 'haberler'),
        _SearchResult(title: 'Piyasa Endeksleri', url: 'booge.com/piyasa', snippet: 'Enflasyon, faiz, döviz ve talep göstergeleri.', page: 'piyasa'),
        _SearchResult(title: 'Rakipler', url: 'booge.com/rakipler', snippet: 'Rakip marketlerin fiyat ve kalite karşılaştırması.', page: 'rakipler'),
      ]);
    }
    return results;
  }

  Widget _resultsPage(GameSession session, dynamic state) {
    final results = _resultsFor(_query, session, state);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 30),
      children: [
        Row(
          children: [
            const _BoogeLogo(size: 24),
            const SizedBox(width: 10),
            Expanded(child: _SearchBox(controller: _searchCtrl, onSubmitted: _search, dense: true, initialText: _query)),
          ],
        ),
        const SizedBox(height: 8),
        Text('Yaklaşık ${results.length * 124} sonuç (${(0.18 + results.length * 0.07).toStringAsFixed(2)} saniye)', style: const TextStyle(fontSize: 11, color: Color(0xFF8A94A6))),
        const SizedBox(height: 10),
        for (final r in results) ...[
          InkWell(
            key: Key('booge_result_${r.page ?? r.appId ?? r.title}'),
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              if (r.appId != null) {
                widget.onOpenApp(r.appId!);
              } else if (r.page != null) {
                _openPage(r.page!);
              }
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.url, style: const TextStyle(fontSize: 11.5, color: Color(0xFF3C7A3C), fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Text(r.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF1A56C4)), maxLines: 2, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 3),
                  Text(r.snippet, style: const TextStyle(fontSize: 12.5, height: 1.4, color: Color(0xFF4B5563)), maxLines: 3, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE8ECF2)),
        ],
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const _BoogeLetter(letter: 'o', color: Color(0xFFEA4335), size: 13),
            const SizedBox(width: 2),
            const _BoogeLetter(letter: 'o', color: Color(0xFFFBBC05), size: 13),
            const SizedBox(width: 2),
            const _BoogeLetter(letter: 'g', color: Color(0xFF4285F4), size: 13),
            const SizedBox(width: 2),
            const _BoogeLetter(letter: 'l', color: Color(0xFF34A853), size: 13),
            const SizedBox(width: 2),
            const _BoogeLetter(letter: 'e', color: Color(0xFFEA4335), size: 13),
          ],
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Sayfa içerikleri
  // ---------------------------------------------------------------------------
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
          SizedBox(
            height: 48,
            child: FilledButton.icon(
              key: const Key('safari_open_edevlet'),
              onPressed: () => widget.onOpenApp('edevlet'),
              icon: const Icon(Icons.open_in_new_rounded, size: 17),
              label: const Text('e-Devlet Uygulamasını Aç'),
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2B5F9E), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
            ),
          ),
        ];
      default:
        return [];
    }
  }
}

class _SearchBox extends StatelessWidget {
  const _SearchBox({required this.controller, required this.onSubmitted, this.dense = false, this.initialText});

  final TextEditingController controller;
  final ValueChanged<String> onSubmitted;
  final bool dense;
  final String? initialText;

  @override
  Widget build(BuildContext context) {
    final field = Container(
      height: dense ? 42 : 48,
      padding: const EdgeInsets.only(left: 14, right: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: const Color(0xFFE2E7F0)),
        boxShadow: dense ? null : const [BoxShadow(color: Color(0x16506B8F), blurRadius: 14, offset: Offset(0, 6))],
      ),
      child: Row(
        children: [
          const Icon(Icons.search_rounded, size: 19, color: Color(0xFF8A94A6)),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              key: const Key('booge_search_field'),
              controller: controller,
              onSubmitted: onSubmitted,
              textInputAction: TextInputAction.search,
              style: TextStyle(fontSize: dense ? 13 : 14, color: AppColors.text),
              decoration: InputDecoration(
                hintText: dense ? 'booge’da ara' : 'booge’da ara veya bir adres yaz',
                hintStyle: TextStyle(fontSize: dense ? 13 : 14, color: const Color(0xFF9AA4B4)),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
              ),
            ),
          ),
          GestureDetector(
            key: const Key('booge_search_button'),
            onTap: () => onSubmitted(controller.text),
            child: Container(
              width: dense ? 32 : 36,
              height: dense ? 32 : 36,
              decoration: const BoxDecoration(color: Color(0xFF4285F4), shape: BoxShape.circle),
              child: const Icon(Icons.search_rounded, size: 18, color: Colors.white),
            ),
          ),
        ],
      ),
    );
    if (initialText != null && controller.text != initialText) {
      controller.text = initialText!;
      controller.selection = TextSelection.collapsed(offset: initialText!.length);
    }
    return field;
  }
}

class _BoogeLogo extends StatelessWidget {
  const _BoogeLogo({super.key, required this.size});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'booge',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          _BoogeLetter(letter: 'b', color: const Color(0xFF4285F4), size: size),
          _BoogeLetter(letter: 'o', color: const Color(0xFFEA4335), size: size),
          _BoogeLetter(letter: 'o', color: const Color(0xFFFBBC05), size: size),
          _BoogeLetter(letter: 'g', color: const Color(0xFF4285F4), size: size),
          _BoogeLetter(letter: 'e', color: const Color(0xFF34A853), size: size),
        ],
      ),
    );
  }
}

class _BoogeLetter extends StatelessWidget {
  const _BoogeLetter({required this.letter, required this.color, required this.size});
  final String letter;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Text(
      letter,
      style: TextStyle(fontSize: size, fontWeight: FontWeight.w800, color: color, height: 1.0, letterSpacing: -1.2),
    );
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

// SoftLinkButton eski çağrılarla uyumluluk için korunur.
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
