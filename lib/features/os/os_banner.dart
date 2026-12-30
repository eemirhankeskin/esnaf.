import 'dart:async';

import 'package:flutter/material.dart';

/// Uygulama içindeyken ekranın üstünden kısa süreliğine inen iOS tarzı bildirim
/// balonu. 2,4 saniye sonra kendiliğinden kapanır; dokununca ilgili uygulamayı açar.
void showOsBanner(
  BuildContext context, {
  required IconData icon,
  required Color foreground,
  required Color background,
  required String title,
  required String body,
  VoidCallback? onTap,
}) {
  final overlay = Overlay.of(context, rootOverlay: true);
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _OsBanner(
      icon: icon,
      foreground: foreground,
      background: background,
      title: title,
      body: body,
      onTap: onTap,
      onDismiss: () {
        if (entry.mounted) entry.remove();
      },
    ),
  );
  overlay.insert(entry);
}

class _OsBanner extends StatefulWidget {
  const _OsBanner({
    required this.icon,
    required this.foreground,
    required this.background,
    required this.title,
    required this.body,
    required this.onDismiss,
    this.onTap,
  });

  final IconData icon;
  final Color foreground;
  final Color background;
  final String title;
  final String body;
  final VoidCallback onDismiss;
  final VoidCallback? onTap;

  @override
  State<_OsBanner> createState() => _OsBannerState();
}

class _OsBannerState extends State<_OsBanner> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 2400), () {
      if (mounted) widget.onDismiss();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: -0.18, end: 0),
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              builder: (context, slide, child) => Opacity(
                opacity: (1 + slide / 0.18).clamp(0.0, 1.0),
                child: Transform.translate(offset: Offset(0, slide * 90), child: child),
              ),
              child: GestureDetector(
                key: const Key('os_banner'),
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  widget.onDismiss();
                  widget.onTap?.call();
                },
                child: Container(
                  padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF9FAFD).withValues(alpha: 0.97),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: Colors.white, width: 1.2),
                    boxShadow: const [BoxShadow(color: Color(0x2A14213D), blurRadius: 24, offset: Offset(0, 10))],
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(color: widget.background, borderRadius: BorderRadius.circular(12)),
                        child: Icon(widget.icon, size: 20, color: widget.foreground),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(widget.title, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF14191F)), maxLines: 1, overflow: TextOverflow.ellipsis),
                            const SizedBox(height: 1),
                            Text(widget.body, style: const TextStyle(fontSize: 11.5, height: 1.3, color: Color(0xFF5F6B7A)), maxLines: 2, overflow: TextOverflow.ellipsis),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Text('şimdi', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Color(0xFF9AA3B2))),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
