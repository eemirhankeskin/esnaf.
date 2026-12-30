import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/providers.dart';
import '../../domain/social/social_ops.dart';
import '../chat/chat_screen.dart' show avatarPalette;
import '../shared/soft_widgets.dart';

/// Gelen arama ekranı: arayanın bilgisi ve "Reddet" / "Aç" düğmeleri.
/// "Aç" true, "Reddet" false döner.
class IncomingCallScreen extends ConsumerWidget {
  const IncomingCallScreen({super.key, required this.npcId, this.notice});

  final String npcId;

  /// Aramayla birlikte gelen son mesaj/ipucu (varsa).
  final String? notice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    final def = session?.content.npcsById[npcId];
    final palette = avatarPalette(npcId);
    final name = def?.name ?? 'Bilinmeyen';
    final subtitle = def == null ? '' : '${def.role} · ${SocialOps.categoryLabel(def.category)}';

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF1D4F3E), Color(0xFF0B2A20)],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              const SizedBox(height: 34),
              const Text(
                'Gelen arama',
                key: Key('incoming_call_status'),
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFFB9DEC9), letterSpacing: 0.4),
              ),
              const SizedBox(height: 26),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.12)),
                child: InitialsAvatar(name: name, size: 112, background: palette.$1, foreground: palette.$2),
              ),
              const SizedBox(height: 18),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Text(
                  name,
                  key: const Key('incoming_call_name'),
                  style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w800, color: Colors.white),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                style: const TextStyle(fontSize: 12.5, color: Color(0xFFA9CDB8)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (notice != null && notice!.trim().isNotEmpty) ...[
                const SizedBox(height: 18),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 30),
                  child: Text(
                    notice!,
                    style: const TextStyle(fontSize: 13, color: Color(0xFFD7EFDF), height: 1.35),
                    textAlign: TextAlign.center,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _IncomingAction(
                    key: const Key('incoming_call_reject'),
                    color: const Color(0xFFE5484D),
                    icon: Icons.call_end_rounded,
                    label: 'Reddet',
                    onTap: () => Navigator.of(context).pop(false),
                  ),
                  _IncomingAction(
                    key: const Key('incoming_call_accept'),
                    color: const Color(0xFF2BB24C),
                    icon: Icons.call_rounded,
                    label: 'Aç',
                    onTap: () => Navigator.of(context).pop(true),
                  ),
                ],
              ),
              const SizedBox(height: 42),
            ],
          ),
        ),
      ),
    );
  }
}

class _IncomingAction extends StatelessWidget {
  const _IncomingAction({
    super.key,
    required this.color,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final Color color;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        GestureDetector(
          onTap: onTap,
          child: Container(
            width: 74,
            height: 74,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: color.withValues(alpha: 0.36), blurRadius: 18, offset: const Offset(0, 8))],
            ),
            child: Icon(icon, color: Colors.white, size: 32),
          ),
        ),
        const SizedBox(height: 10),
        Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Colors.white)),
      ],
    );
  }
}
