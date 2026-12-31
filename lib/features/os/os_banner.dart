import 'dart:async';

import 'package:flutter/material.dart';

/// Bildirim balonunun ekranda kalma süresi.
const Duration kOsBannerVisibleDuration = Duration(milliseconds: 5000);

/// Uygulama içindeyken ekranın üstünden kısa süreliğine inen iOS tarzı bildirim
/// balonu. [kOsBannerVisibleDuration] sonra kendiliğinden kapanır; dokununca
/// ilgili uygulamayı/sohbeti açar, yukarı itilince hemen kapanır.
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
    // Kök Overlay'de Material atası olmadığından Text varsayılan olarak sarı
    // alt çizgiyle çizilirdi; şeffaf Material ile normal metin stili sağlanır.
    builder: (_) => Material(
      type: MaterialType.transparency,
      child: _OsBanner(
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
    ),
  );
  overlay.insert(entry);
}

/// Gelen arama üst balonu: tam ekran açmadan arayanın adını ve Reddet / Aç
/// düğmelerini gösterir. Yanıtlanmazsa [duration] sonunda kendiliğinden kapanır.
void showIncomingCallBanner(
  BuildContext context, {
  required String callerName,
  required String roleLabel,
  required VoidCallback onAccept,
  required VoidCallback onReject,
  Duration duration = const Duration(seconds: 12),
}) {
  final overlay = Overlay.of(context, rootOverlay: true);
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => Material(
      type: MaterialType.transparency,
      child: _IncomingCallBanner(
        callerName: callerName,
        roleLabel: roleLabel,
        duration: duration,
        onAccept: () {
          if (entry.mounted) entry.remove();
          onAccept();
        },
        onReject: () {
          if (entry.mounted) entry.remove();
          onReject();
        },
        onDismiss: () {
          if (entry.mounted) entry.remove();
        },
      ),
    ),
  );
  overlay.insert(entry);
}

class _IncomingCallBanner extends StatefulWidget {
  const _IncomingCallBanner({
    required this.callerName,
    required this.roleLabel,
    required this.duration,
    required this.onAccept,
    required this.onReject,
    required this.onDismiss,
  });

  final String callerName;
  final String roleLabel;
  final Duration duration;
  final VoidCallback onAccept;
  final VoidCallback onReject;
  final VoidCallback onDismiss;

  @override
  State<_IncomingCallBanner> createState() => _IncomingCallBannerState();
}

class _IncomingCallBannerState extends State<_IncomingCallBanner> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.duration, () {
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
              child: Container(
                key: const Key('incoming_call_banner'),
                padding: const EdgeInsets.fromLTRB(10, 10, 8, 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF7FBF8).withValues(alpha: 0.98),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: Colors.white, width: 1.2),
                  boxShadow: const [BoxShadow(color: Color(0x2A14213D), blurRadius: 24, offset: Offset(0, 10))],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(color: const Color(0xFFE3F8E9), borderRadius: BorderRadius.circular(12)),
                      child: const Icon(Icons.phone_in_talk_rounded, size: 20, color: Color(0xFF1E9E43)),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.callerName,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF14191F), decoration: TextDecoration.none),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 1),
                          Text(
                            'Gelen arama',
                            key: const Key('incoming_call_status'),
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF1E9E43), decoration: TextDecoration.none),
                          ),
                          Text(
                            widget.roleLabel,
                            style: const TextStyle(fontSize: 10.5, color: Color(0xFF5F6B7A), decoration: TextDecoration.none),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    _IncomingBannerButton(
                      key: const Key('incoming_call_reject'),
                      label: 'Reddet',
                      icon: Icons.call_end_rounded,
                      background: const Color(0xFFFBE5E7),
                      foreground: const Color(0xFFD64545),
                      onTap: widget.onReject,
                    ),
                    const SizedBox(width: 6),
                    _IncomingBannerButton(
                      key: const Key('incoming_call_accept'),
                      label: 'Aç',
                      icon: Icons.call_rounded,
                      background: const Color(0xFF2BB24C),
                      foreground: Colors.white,
                      onTap: widget.onAccept,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _IncomingBannerButton extends StatelessWidget {
  const _IncomingBannerButton({
    super.key,
    required this.label,
    required this.icon,
    required this.background,
    required this.foreground,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color background;
  final Color foreground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(99)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: foreground),
            const SizedBox(width: 4),
            Text(label, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: foreground)),
          ],
        ),
      ),
    );
  }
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
    _timer = Timer(kOsBannerVisibleDuration, () {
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
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: -0.18, end: 0),
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              builder: (context, slide, child) => Opacity(
                opacity: (1 + slide / 0.18).clamp(0.0, 1.0),
                child: Transform.translate(offset: Offset(0, slide * 90), child: child),
              ),
              child: Dismissible(
                key: const ValueKey('os_banner_dismissible'),
                direction: DismissDirection.up,
                dismissThresholds: const {DismissDirection.up: 0.18},
                resizeDuration: null,
                onDismissed: (_) => widget.onDismiss(),
                child: GestureDetector(
                  key: const Key('os_banner'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    widget.onDismiss();
                    widget.onTap?.call();
                  },
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF9FAFD).withValues(alpha: 0.97),
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(color: Colors.white, width: 1.2),
                      boxShadow: const [BoxShadow(color: Color(0x3314213D), blurRadius: 28, offset: Offset(0, 12))],
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(color: widget.background, borderRadius: BorderRadius.circular(14)),
                          child: Icon(widget.icon, size: 24, color: widget.foreground),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                widget.title,
                                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: Color(0xFF14191F), decoration: TextDecoration.none),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                widget.body,
                                style: const TextStyle(fontSize: 13, height: 1.3, color: Color(0xFF5F6B7A), decoration: TextDecoration.none),
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'şimdi',
                          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: Color(0xFF9AA3B2), decoration: TextDecoration.none),
                        ),
                      ],
                    ),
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
