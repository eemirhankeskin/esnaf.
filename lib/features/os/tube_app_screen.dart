import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../core/money.dart';
import '../../domain/entities/tube.dart';
import '../shared/soft_widgets.dart';

const _tubeRed = Color(0xFFE50914);
const _tubeBg = Color(0xFF0D0D10);
const _tubeMuted = Color(0xFF9A9AA6);

class _TubeVideo {
  const _TubeVideo(this.title, this.channel, this.views, this.minutes, this.icon, this.colors);
  final String title;
  final String channel;
  final String views;
  final String minutes;
  final IconData icon;
  final List<Color> colors;
}

const _videos = <_TubeVideo>[
  _TubeVideo('Mahalle Fırını sabah mesaisi', 'Esnaf Günlüğü', '12 B görüntülenme', '04:12', Icons.bakery_dining_rounded, [Color(0xFF4A2B12), Color(0xFFC77B2B)]),
  _TubeVideo('Borsa günlük kapanış özeti', 'Piyasa Masası', '8,4 B görüntülenme', '06:30', Icons.candlestick_chart_rounded, [Color(0xFF0E3B2B), Color(0xFF1FA36B)]),
  _TubeVideo('Sahibinden dükkân turu', 'Ev Gezmesi', '23 B görüntülenme', '09:05', Icons.storefront_rounded, [Color(0xFF3B2D00), Color(0xFFD6A91C)]),
  _TubeVideo('Yeni araba tanıtımı', 'Oto Vitrin', '31 B görüntülenme', '11:40', Icons.directions_car_filled_rounded, [Color(0xFF152B45), Color(0xFF2F76C7)]),
  _TubeVideo('Esnaf Blues · akustik', 'Mahalle Kayıtları', '5,1 B görüntülenme', '03:18', Icons.music_note_rounded, [Color(0xFF3A1D3E), Color(0xFF9B4BA8)]),
];

/// YouTube tarzı karanlık Tube uygulaması: akış ve reklam izleyerek
/// reklam geliri kazanma. Üstteki reklam kartı 5 saniyelik izleme sonunda
/// [TubeState.adRewardKurus] kadar geliri işletme kasasına yazar.
class TubeAppScreen extends ConsumerWidget {
  const TubeAppScreen({super.key, required this.session});

  final GameSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = session.state;
    final day = state.currentDayNumber;
    final remaining = state.tube.adsRemainingOn(day);
    final reward = TubeState.adRewardKurus;

    return ColoredBox(
      color: _tubeBg,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          // Marka şeridi
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: Row(
              children: [
                Container(width: 30, height: 22, decoration: BoxDecoration(color: _tubeRed, borderRadius: BorderRadius.circular(6)), child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 18)),
                const SizedBox(width: 7),
                const Text('Tube', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: -0.4)),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(99)),
                  child: Text('Günlük kalan: $remaining/${TubeState.maxDailyAds}', key: const Key('tube_daily_remaining'), style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Colors.white)),
                ),
              ],
            ),
          ),
          // Reklam izleme kartı
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 14),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF3A0A10), Color(0xFF1B1B22)]),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _tubeRed.withValues(alpha: 0.35)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3), decoration: BoxDecoration(color: _tubeRed, borderRadius: BorderRadius.circular(5)), child: const Text('REKLAM', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 0.6))),
                    const SizedBox(width: 8),
                    const Expanded(child: Text('Reklam izle, kazan', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: Colors.white))),
                    const Icon(Icons.play_circle_fill_rounded, color: _tubeRed, size: 28),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Kısa bir reklamı sonuna kadar izle; reklam geliri doğrudan işletme kasana yazılır.',
                  style: TextStyle(fontSize: 11.5, height: 1.35, color: Color(0xFFD3D3DC)),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Bu reklamın ödülü', style: TextStyle(fontSize: 10.5, color: _tubeMuted)),
                          Text('+${formatMoney(reward, whole: true)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF7CE3A4))),
                        ],
                      ),
                    ),
                    SizedBox(
                      height: 40,
                      child: FilledButton.icon(
                        key: const Key('tube_ad_watch'),
                        onPressed: remaining <= 0 || session.busy
                            ? null
                            : () => showSoftSheet<void>(
                                  context: context,
                                  builder: (_) => _AdPlayerSheet(session: session, rewardKurus: reward),
                                ),
                        icon: const Icon(Icons.ondemand_video_rounded, size: 17),
                        label: Text(remaining <= 0 ? 'Bugünlük bitti' : 'Reklamı İzle', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                        style: FilledButton.styleFrom(
                          backgroundColor: _tubeRed,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: const Color(0xFF3A3A42),
                          disabledForegroundColor: _tubeMuted,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Toplam reklam geliri: ${formatMoney(state.tube.totalRewardKurus, whole: true)} · ${state.tube.totalAdsWatched} reklam izlendi',
                  key: const Key('tube_total_earned'),
                  style: const TextStyle(fontSize: 10.5, color: _tubeMuted),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 18, 16, 8),
            child: Text('Önerilen videolar', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: Colors.white)),
          ),
          for (var i = 0; i < _videos.length; i++) _VideoRow(video: _videos[i]),
        ],
      ),
    );
  }
}

class _VideoRow extends StatelessWidget {
  const _VideoRow({required this.video});
  final _TubeVideo video;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 132,
            height: 74,
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: video.colors),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Stack(
              children: [
                Center(child: Icon(video.icon, color: Colors.white.withValues(alpha: 0.9), size: 30)),
                Positioned(
                  right: 5,
                  bottom: 5,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.72), borderRadius: BorderRadius.circular(4)),
                    child: Text(video.minutes, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Colors.white)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(video.title, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Colors.white, height: 1.25), maxLines: 2, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                Text(video.channel, style: const TextStyle(fontSize: 10.5, color: _tubeMuted)),
                const SizedBox(height: 1),
                Text('${video.views} · ${video.minutes}', style: const TextStyle(fontSize: 10.5, color: _tubeMuted)),
              ],
            ),
          ),
          const Icon(Icons.more_vert_rounded, size: 18, color: _tubeMuted),
        ],
      ),
    );
  }
}

class _AdPlayerSheet extends ConsumerStatefulWidget {
  const _AdPlayerSheet({required this.session, required this.rewardKurus});

  final GameSession session;
  final int rewardKurus;

  @override
  ConsumerState<_AdPlayerSheet> createState() => _AdPlayerSheetState();
}

class _AdPlayerSheetState extends ConsumerState<_AdPlayerSheet> {
  static const int _totalSeconds = 5;
  Timer? _timer;
  int _elapsed = 0;
  bool _claiming = false;
  bool _done = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_elapsed >= _totalSeconds) return;
      setState(() => _elapsed++);
      if (_elapsed >= _totalSeconds) {
        _timer?.cancel();
        _claim();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _claim() async {
    if (_claiming || _done) return;
    setState(() => _claiming = true);
    final result = await ref.read(gameSessionProvider.notifier).watchTubeAd();
    if (!mounted) return;
    setState(() {
      _claiming = false;
      _done = result.ok;
      _message = result.message;
    });
    if (result.ok) showAppSnack(context, result.message);
  }

  @override
  Widget build(BuildContext context) {
    final progress = (_elapsed / _totalSeconds).clamp(0.0, 1.0);
    final remaining = _totalSeconds - _elapsed;
    return Container(
      key: const Key('tube_ad_player'),
      decoration: const BoxDecoration(color: _tubeBg, borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3), decoration: BoxDecoration(color: _tubeRed, borderRadius: BorderRadius.circular(5)), child: const Text('REKLAM', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 0.6))),
                  const SizedBox(width: 8),
                  const Expanded(child: Text('Sponsorlu içerik', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white))),
                  IconButton(onPressed: _done ? () => Navigator.of(context).pop() : null, icon: Icon(Icons.close_rounded, color: _done ? Colors.white70 : Colors.white24)),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                height: 170,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFE50914), Color(0xFF2A2A33)]),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Center(
                  child: _done
                      ? const Icon(Icons.check_circle_rounded, color: Colors.white, size: 58)
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.storefront_rounded, color: Colors.white, size: 44),
                            const SizedBox(height: 8),
                            Text(
                              _claiming ? 'Ödül hazırlanıyor…' : 'Reklam oynatılıyor · $remaining sn',
                              key: const Key('tube_ad_countdown'),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white),
                            ),
                          ],
                        ),
                ),
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 7,
                  backgroundColor: const Color(0xFF2A2A33),
                  valueColor: const AlwaysStoppedAnimation<Color>(_tubeRed),
                ),
              ),
              const SizedBox(height: 12),
              if (_done) ...[
                Text(
                  'Teşekkürler! +${formatMoney(widget.rewardKurus, whole: true)} reklam geliri hesabına eklendi.',
                  key: const Key('tube_ad_done'),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF7CE3A4)),
                ),
                const SizedBox(height: 14),
                FilledButton(
                  key: const Key('tube_ad_close'),
                  onPressed: () => Navigator.of(context).pop(),
                  style: FilledButton.styleFrom(backgroundColor: _tubeRed, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                  child: const Text('Harika, kapat', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ] else
                Text(
                  _message ?? 'Reklamı sonuna kadar izle, ödülünü kazan.',
                  style: TextStyle(fontSize: 12, color: _message == null ? _tubeMuted : const Color(0xFFF3A6AB)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
