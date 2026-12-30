import 'package:flutter/material.dart';

import '../../application/session/game_session.dart';
import '../../core/theme/app_theme.dart';

/// Borsa uygulaması (ilk sürüm): ekonomi paneli ve piyasa göstergeleri.
/// Hisse/altın/döviz alım-satımı sonraki sürümde bu uygulamaya eklenecek.
class BorsaAppScreen extends StatelessWidget {
  const BorsaAppScreen({super.key, required this.session});

  final GameSession session;

  @override
  Widget build(BuildContext context) {
    final e = session.state.economy;
    final rate = (e.policyRateBps / 100).toStringAsFixed(2).replaceAll('.', ',');
    final inflation = (e.monthlyInflationBps / 100).toStringAsFixed(2).replaceAll('.', ',');
    final fx = (e.fxMicros / 1000000).toStringAsFixed(2).replaceAll('.', ',');
    final growth = (e.gdpGrowthBps / 100).toStringAsFixed(1).replaceAll('.', ',');
    final unemployment = (e.unemploymentBps / 100).toStringAsFixed(1).replaceAll('.', ',');

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 30),
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF23262F), Color(0xFF3B4050)]),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('PİYASA ÖZETİ', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white70, letterSpacing: 0.6)),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(child: Text('Dolar / TL', style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 14, fontWeight: FontWeight.w600))),
                  Text('₺$fx', style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800, height: 1.0)),
                ],
              ),
              const SizedBox(height: 4),
              Text('Politika faizi %$rate · Aylık enflasyon %$inflation', style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _SectionTitle('Piyasa Göstergeleri'),
        _StockRow(label: 'Politika Faizi', value: '%$rate', change: 'TCMB', positive: e.policyRateBps <= 3500),
        _StockRow(label: 'Aylık Enflasyon', value: '%$inflation', change: 'TÜFE', positive: e.monthlyInflationBps <= 200),
        _StockRow(label: 'Dolar / TL', value: '₺$fx', change: 'Döviz', positive: true),
        _StockRow(label: 'Tüketici Güveni', value: '${e.consumerConfidence} / 100', change: e.consumerConfidence >= 55 ? 'İyimser' : 'Temkinli', positive: e.consumerConfidence >= 55),
        _StockRow(label: 'Büyüme', value: '%$growth', change: 'GSYH', positive: e.gdpGrowthBps >= 0),
        _StockRow(label: 'İşsizlik', value: '%$unemployment', change: 'İşgücü', positive: e.unemploymentBps <= 900),
        _StockRow(label: 'Tedarikçi Maliyet Endeksi', value: (e.supplierCostIndexMicros / 1000000).toStringAsFixed(3).replaceAll('.', ','), change: 'Maliyet', positive: e.supplierCostIndexMicros <= 1000000),
        _StockRow(label: 'Talep Endeksi', value: (e.demandIndexMicros / 1000000).toStringAsFixed(3).replaceAll('.', ','), change: 'Talep', positive: e.demandIndexMicros >= 1000000),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: const Color(0xFFEDEFF3), borderRadius: BorderRadius.circular(16)),
          child: Row(
            children: [
              const Icon(Icons.candlestick_chart_rounded, size: 22, color: Color(0xFF1C1C1E)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Hisse senedi, altın ve döviz alım-satımı yakında Borsa uygulamasına eklenecek. Şimdilik piyasa göstergelerini buradan takip edebilirsin.',
                  style: AppText.small.copyWith(height: 1.4),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 2, 2, 8),
      child: Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textSecondary, letterSpacing: 0.4)),
    );
  }
}

class _StockRow extends StatelessWidget {
  const _StockRow({required this.label, required this.value, required this.change, required this.positive});
  final String label;
  final String value;
  final String change;
  final bool positive;

  @override
  Widget build(BuildContext context) {
    final color = positive ? const Color(0xFF1C8F62) : const Color(0xFFD9565F);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: const [BoxShadow(color: Color(0x0E506B8F), blurRadius: 10, offset: Offset(0, 4))]),
      child: Row(
        children: [
          Expanded(child: Text(label, style: AppText.bodyStrong)),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(value, style: AppText.bodyStrong),
              Text(change, style: AppText.small.copyWith(color: color, fontWeight: FontWeight.w700)),
            ],
          ),
        ],
      ),
    );
  }
}
