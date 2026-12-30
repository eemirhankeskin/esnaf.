import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/providers.dart';
import '../../domain/social/social_ops.dart';
import '../chat/chat_screen.dart' show avatarPalette;
import '../shared/soft_widgets.dart';

/// Saniye cinsinden görüşme süresini "12 dk 34 sn" biçiminde gösterir.
String formatCallDuration(int seconds) {
  final safe = seconds < 0 ? 0 : seconds;
  final m = safe ~/ 60;
  final s = safe % 60;
  if (m == 0) return '$s sn';
  return '$m dk ${s.toString().padLeft(2, '0')} sn';
}

/// Gerçekçi sesli arama ekranı: kişi bilgisi, "Aranıyor… / Görüşme sürüyor"
/// durumu, canlı süre sayacı, dekoratif kontroller ve kırmızı kapat düğmesi.
/// Kapatınca 1 zaman bloğu harcanır, ilişki/güven güncellenir ve arama süresi
/// Telefon uygulamasındaki arama geçmişine kaydedilir.
class CallScreen extends ConsumerStatefulWidget {
  const CallScreen({
    super.key,
    required this.npcId,
    this.incomingCallId,
    this.topicId,
    this.topicLabel,
  });

  final String npcId;

  /// Gelen arama yanıtlandıysa mevcut arama kaydının kimliği.
  final String? incomingCallId;

  /// "Şu konuda konuş" kısayolundan açıldıysa konu kimliği ve etiketi.
  final String? topicId;
  final String? topicLabel;

  @override
  ConsumerState<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends ConsumerState<CallScreen> {
  Timer? _timer;
  int _elapsed = 0;
  bool _ending = false;
  bool _muted = false;
  bool _speaker = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _ending) return;
      setState(() => _elapsed++);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _hangUp() async {
    if (_ending) return;
    setState(() => _ending = true);
    _timer?.cancel();
    final seconds = _elapsed < 1 ? 1 : _elapsed;
    final controller = ref.read(gameSessionProvider.notifier);
    final topicId = widget.topicId;
    if (topicId != null) {
      final topicResult = await controller.callWithTopic(widget.npcId, topicId, seconds);
      if (!mounted) return;
      final name = ref.read(gameSessionProvider).valueOrNull?.content.npcsById[widget.npcId]?.name ?? 'Kişi';
      Navigator.of(context).pop<String>(
        topicResult.ok ? '$name ile ${formatCallDuration(seconds)} görüşüldü.' : topicResult.message,
      );
      return;
    }
    final timeResult = await controller.spendTimeWithNpc(widget.npcId);
    if (!mounted) return;
    final incomingId = widget.incomingCallId;
    final callResult = incomingId != null
        ? await controller.finishIncomingCall(incomingId, seconds)
        : await controller.recordCall(widget.npcId, seconds);
    if (!mounted) return;
    final name = ref.read(gameSessionProvider).valueOrNull?.content.npcsById[widget.npcId]?.name ?? 'Kişi';
    if (!timeResult.ok) {
      Navigator.of(context).pop<String>(timeResult.message);
      return;
    }
    Navigator.of(context).pop<String>(
      callResult.ok ? '$name ile ${formatCallDuration(seconds)} görüşüldü.' : callResult.message,
    );
  }

  String _clock(int totalSeconds) {
    final m = totalSeconds ~/ 60;
    final s = totalSeconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final def = session.content.npcsById[widget.npcId];
    if (def == null) {
      return const Scaffold(backgroundColor: Color(0xFF0B2A20), body: Center(child: Text('Kişi bulunamadı.', style: TextStyle(color: Colors.white))));
    }
    final palette = avatarPalette(def.id);
    final connected = widget.incomingCallId != null || widget.topicId != null || _elapsed >= 1;

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF164D3B), Color(0xFF0B2A20)]),
        ),
        child: SafeArea(
          child: Column(
            children: [
              const SizedBox(height: 26),
              Text(
                connected ? 'Görüşme sürüyor' : 'Aranıyor…',
                key: const Key('call_status'),
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFFB9DEC9), letterSpacing: 0.4),
              ),
              const SizedBox(height: 26),
              Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.12)),
                child: InitialsAvatar(name: def.name, size: 108, background: palette.$1, foreground: palette.$2),
              ),
              const SizedBox(height: 18),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Text(def.name, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: Colors.white), textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(height: 6),
              Text('${def.role} · ${SocialOps.categoryLabel(def.category)}', style: const TextStyle(fontSize: 12.5, color: Color(0xFFA9CDB8)), maxLines: 1, overflow: TextOverflow.ellipsis),
              if (widget.topicLabel != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(99)),
                  child: Text(
                    'Konu: ${widget.topicLabel}',
                    key: const Key('call_topic_label'),
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFFD7EFDF)),
                  ),
                ),
              ],
              const SizedBox(height: 22),
              Text(
                _clock(_elapsed),
                key: const Key('call_timer'),
                style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w300, color: Colors.white, letterSpacing: 1.5, fontFeatures: [FontFeature.tabularFigures()]),
              ),
              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _CallControl(
                    key: const Key('call_mute_button'),
                    icon: _muted ? Icons.mic_off_rounded : Icons.mic_rounded,
                    label: 'Sessiz',
                    active: _muted,
                    onTap: () => setState(() => _muted = !_muted),
                  ),
                  const SizedBox(width: 26),
                  _CallControl(
                    key: const Key('call_speaker_button'),
                    icon: _speaker ? Icons.volume_up_rounded : Icons.volume_down_rounded,
                    label: 'Hoparlör',
                    active: _speaker,
                    onTap: () => setState(() => _speaker = !_speaker),
                  ),
                  const SizedBox(width: 26),
                  const _CallControl(icon: Icons.dialpad_rounded, label: 'Tuşlar'),
                ],
              ),
              const SizedBox(height: 26),
              GestureDetector(
                key: const Key('call_end_button'),
                onTap: _ending ? null : _hangUp,
                child: Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: _ending ? const Color(0xFFB85555) : const Color(0xFFE5484D),
                    shape: BoxShape.circle,
                    boxShadow: [BoxShadow(color: const Color(0xFFE5484D).withValues(alpha: 0.4), blurRadius: 18, offset: const Offset(0, 8))],
                  ),
                  child: _ending
                      ? const Padding(padding: EdgeInsets.all(22), child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                      : const Icon(Icons.call_end_rounded, color: Colors.white, size: 32),
                ),
              ),
              const SizedBox(height: 10),
              const Text('Kapat', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white70)),
              const SizedBox(height: 22),
            ],
          ),
        ),
      ),
    );
  }
}

class _CallControl extends StatelessWidget {
  const _CallControl({super.key, required this.icon, required this.label, this.active = false, this.onTap});

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        GestureDetector(
          onTap: onTap,
          child: Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: active ? Colors.white : Colors.white.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 24, color: active ? const Color(0xFF0B2A20) : Colors.white),
          ),
        ),
        const SizedBox(height: 7),
        Text(label, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: Color(0xFFB9DEC9))),
      ],
    );
  }
}
