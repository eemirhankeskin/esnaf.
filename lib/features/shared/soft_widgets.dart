import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

class SoftGradient extends StatelessWidget {
  const SoftGradient({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.bgTop, AppColors.bgMid, AppColors.bgBottom],
          stops: [0.0, 0.48, 1.0],
        ),
      ),
      child: child,
    );
  }
}

class SoftCard extends StatelessWidget {
  const SoftCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.margin = EdgeInsets.zero,
    this.onTap,
    this.color = AppColors.surface,
    this.radius = 26,
    this.clip = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final VoidCallback? onTap;
  final Color color;
  final double radius;
  final bool clip;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: const [
          BoxShadow(color: Color(0x18506B8F), blurRadius: 28, offset: Offset(0, 12)),
          BoxShadow(color: Color(0x0CFFFFFF), blurRadius: 2, offset: Offset(0, -1)),
        ],
      ),
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(radius),
        clipBehavior: clip ? Clip.antiAlias : Clip.none,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(radius),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class SoftPill extends StatelessWidget {
  const SoftPill(
    this.label, {
    super.key,
    this.icon,
    this.background = AppColors.primarySoft,
    this.foreground = AppColors.primary,
    this.fontSize = 12,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
  });

  const SoftPill.neutral(this.label, {super.key, this.icon, this.fontSize = 12, this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 7)})
      : background = const Color(0xFFE9EEF6),
        foreground = AppColors.textSecondary;

  const SoftPill.success(this.label, {super.key, this.icon, this.fontSize = 12, this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 7)})
      : background = AppColors.successSoft,
        foreground = AppColors.success;

  const SoftPill.danger(this.label, {super.key, this.icon, this.fontSize = 12, this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 7)})
      : background = AppColors.dangerSoft,
        foreground = AppColors.danger;

  const SoftPill.warning(this.label, {super.key, this.icon, this.fontSize = 12, this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 7)})
      : background = AppColors.warningSoft,
        foreground = AppColors.warning;

  final String label;
  final IconData? icon;
  final Color background;
  final Color foreground;
  final double fontSize;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: fontSize + 3, color: foreground),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w700, color: foreground, height: 1.15),
            ),
          ),
        ],
      ),
    );
  }
}

class ProgressStat extends StatelessWidget {
  const ProgressStat({
    super.key,
    required this.label,
    required this.progress,
    this.valueText,
    this.color = AppColors.primary,
    this.showValue = true,
  });

  final String label;
  final double progress;
  final String? valueText;
  final Color color;
  final bool showValue;

  @override
  Widget build(BuildContext context) {
    final p = progress.clamp(0.0, 1.0).toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: AppText.small, maxLines: 1, overflow: TextOverflow.ellipsis)),
            if (showValue) ...[
              const SizedBox(width: 8),
              Text(valueText ?? '%${(p * 100).round()}', style: AppText.label.copyWith(color: AppColors.text, fontWeight: FontWeight.w700)),
            ],
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: p,
            minHeight: 8,
            backgroundColor: const Color(0xFFE1E8F3),
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }
}

class SegmentedPills extends StatelessWidget {
  const SegmentedPills({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
    this.margin = EdgeInsets.zero,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [BoxShadow(color: Color(0x12506B8F), blurRadius: 20, offset: Offset(0, 8))],
      ),
      child: Row(
        children: List.generate(labels.length, (i) {
          final selected = i == selectedIndex;
          return Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onChanged(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected ? AppColors.primarySoft : Colors.transparent,
                  borderRadius: BorderRadius.circular(17),
                ),
                child: Text(
                  labels[i],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: selected ? AppColors.primary : AppColors.textSecondary,
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    this.eyebrow,
    required this.title,
    this.subtitle,
    this.trailing,
    this.useDisplayStyle = false,
    this.padding = const EdgeInsets.fromLTRB(22, 14, 22, 14),
  });

  final String? eyebrow;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final bool useDisplayStyle;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (eyebrow != null) ...[
                  Text(eyebrow!, style: AppText.eyebrow, maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 4),
                ],
                Text(title, style: useDisplayStyle ? AppText.display : AppText.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                if (subtitle != null) ...[
                  const SizedBox(height: 6),
                  Text(subtitle!, style: AppText.meta),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 12), trailing!],
        ],
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.trailing, this.margin = const EdgeInsets.fromLTRB(4, 20, 4, 10)});

  final String title;
  final Widget? trailing;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: margin,
      child: Row(
        children: [
          Expanded(child: Text(title, style: AppText.cardTitle)),
          ?trailing,
        ],
      ),
    );
  }
}

class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar({super.key, required this.name, this.size = 44, this.background = AppColors.primarySoft, this.foreground = AppColors.primary});

  final String name;
  final double size;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final trimmed = name.trim();
    final letter = trimmed.isEmpty ? '?' : trimmed.substring(0, 1).toUpperCase();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: background, shape: BoxShape.circle),
      child: Text(
        letter,
        style: TextStyle(fontSize: size * 0.38, fontWeight: FontWeight.w800, color: foreground, height: 1),
      ),
    );
  }
}

enum SoftButtonVariant { primary, secondary, danger, ghost }

class SoftButton extends StatelessWidget {
  const SoftButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.variant = SoftButtonVariant.primary,
    this.busy = false,
    this.dense = false,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final SoftButtonVariant variant;
  final bool busy;
  final bool dense;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (variant) {
      SoftButtonVariant.primary => (AppColors.primary, Colors.white),
      SoftButtonVariant.secondary => (AppColors.primarySoft, AppColors.primary),
      SoftButtonVariant.danger => (AppColors.dangerSoft, AppColors.danger),
      SoftButtonVariant.ghost => (Colors.transparent, AppColors.primary),
    };
    final button = FilledButton(
      onPressed: busy ? null : onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: fg,
        disabledBackgroundColor: variant == SoftButtonVariant.primary ? const Color(0xFFB9C8DE) : AppColors.surfaceMuted,
        disabledForegroundColor: Colors.white,
        elevation: 0,
        shadowColor: Colors.transparent,
        minimumSize: Size(0, dense ? 40 : 54),
        padding: EdgeInsets.symmetric(horizontal: dense ? 14 : 22, vertical: dense ? 8 : 14),
        shape: const StadiumBorder(),
        textStyle: TextStyle(fontSize: dense ? 13 : 15, fontWeight: FontWeight.w700, letterSpacing: 0),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (busy)
            const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
          else if (icon != null)
            Icon(icon, size: dense ? 16 : 19),
          if (busy || icon != null) const SizedBox(width: 8),
          Flexible(
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

class CircleBackButton extends StatelessWidget {
  const CircleBackButton({super.key, this.onTap});
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap ?? () => Navigator.of(context).maybePop(),
        child: const SizedBox(width: 44, height: 44, child: Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: AppColors.text)),
      ),
    );
  }
}

/// Alt sayfa (modül) ekranları için ortak zemin, başlık ve geri düğmesi.
class SubPageScaffold extends StatelessWidget {
  const SubPageScaffold({
    super.key,
    required this.title,
    required this.child,
    this.eyebrow,
    this.trailing,
    this.scrollable = true,
    this.embedded = false,
    this.hideHeader = false,
  });

  final String title;
  final String? eyebrow;
  final Widget? trailing;
  final Widget child;
  final bool scrollable;

  /// Telefon kabuğu içinde uygulama sayfası olarak gömülüyken kendi Scaffold ve
  /// geri düğmesi yerine yalnızca başlık + içerik sütununu kullanır.
  final bool embedded;

  /// Uygulama çerçevesi zaten başlık gösteriyorsa iç başlığı gizler (OS tutarlılığı).
  final bool hideHeader;

  @override
  Widget build(BuildContext context) {
    if (embedded) {
      return Column(
        children: [
          if (!hideHeader)
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (eyebrow != null) Text(eyebrow!, style: AppText.meta, maxLines: 1, overflow: TextOverflow.ellipsis),
                        Text(title, style: AppText.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                  if (trailing != null) ...[const SizedBox(width: 10), trailing!],
                ],
              ),
            ),
          Expanded(
            child: scrollable
                ? SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 190),
                    child: child,
                  )
                : Padding(padding: const EdgeInsets.fromLTRB(20, 10, 20, 0), child: child),
          ),
        ],
      );
    }
    return Scaffold(
      backgroundColor: AppColors.bgTop,
      resizeToAvoidBottomInset: true,
      body: SoftGradient(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 20, 6),
                    child: Row(
                      children: [
                        CircleBackButton(key: const Key('subpage_back')),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (eyebrow != null) Text(eyebrow!, style: AppText.meta, maxLines: 1, overflow: TextOverflow.ellipsis),
                              Text(title, style: AppText.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                            ],
                          ),
                        ),
                        if (trailing != null) ...[const SizedBox(width: 10), trailing!],
                      ],
                    ),
                  ),
                  Expanded(
                    child: scrollable
                        ? SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(20, 10, 20, 36),
                            child: child,
                          )
                        : Padding(padding: const EdgeInsets.fromLTRB(20, 10, 20, 0), child: child),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SoftEmptyState extends StatelessWidget {
  const SoftEmptyState({super.key, required this.icon, required this.title, required this.body, this.action, this.leading});

  final IconData icon;
  final String title;
  final String body;
  final Widget? action;

  /// İkon dairesi yerine gösterilecek özel görsel (ör. pixel-art nesne).
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          leading ??
              Container(
                width: 64,
                height: 64,
                decoration: const BoxDecoration(color: AppColors.primarySoft, shape: BoxShape.circle),
                child: Icon(icon, color: AppColors.primary, size: 28),
              ),
          const SizedBox(height: 14),
          Text(title, style: AppText.cardTitle, textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Text(body, style: AppText.meta, textAlign: TextAlign.center),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    );
  }
}

class SoftSheetBody extends StatelessWidget {
  const SoftSheetBody({super.key, required this.title, this.subtitle, required this.child});

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: AppText.sheetTitle),
        if (subtitle != null) ...[
          const SizedBox(height: 6),
          Text(subtitle!, style: AppText.meta),
        ],
        const SizedBox(height: 18),
        child,
      ],
    );
  }
}

Future<T?> showSoftSheet<T>({required BuildContext context, required WidgetBuilder builder, WidgetBuilder? footer}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x520E1B2C),
    builder: (sheetContext) {
      final mq = MediaQuery.of(sheetContext);
      return Padding(
        padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 560, maxHeight: mq.size.height * 0.92),
          child: Container(
            decoration: const BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
              boxShadow: [BoxShadow(color: Color(0x330E1B2C), blurRadius: 40, offset: Offset(0, -8))],
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 10, bottom: 2),
                    child: Container(
                      width: 42,
                      height: 5,
                      decoration: BoxDecoration(color: const Color(0xFFC8D3E2), borderRadius: BorderRadius.circular(99)),
                    ),
                  ),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(22, 12, 22, footer == null ? 26 : 10),
                      child: builder(sheetContext),
                    ),
                  ),
                  if (footer != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 8, 22, 12),
                      child: footer(sheetContext),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

OverlayEntry? _activeAppToast;

/// Alt kısımda, dokunuşları engellemeyen, yumuşak gölgeli koyu bilgi balonu.
void showAppSnack(BuildContext context, String message, {bool error = false}) {
  final overlay = Overlay.maybeOf(context);
  if (overlay == null) return;
  final old = _activeAppToast;
  if (old != null && old.mounted) old.remove();
  _activeAppToast = null;
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (ctx) => Positioned(
      left: 18,
      right: 18,
      bottom: 10,
      child: IgnorePointer(
        child: SafeArea(
          top: false,
          child: Material(
            type: MaterialType.transparency,
            child: _AppToast(
              message: message,
              error: error,
              onDone: () {
                if (entry.mounted) entry.remove();
                if (identical(_activeAppToast, entry)) _activeAppToast = null;
              },
            ),
          ),
        ),
      ),
    ),
  );
  _activeAppToast = entry;
  overlay.insert(entry);
}

class _AppToast extends StatefulWidget {
  const _AppToast({required this.message, required this.error, required this.onDone});
  final String message;
  final bool error;
  final VoidCallback onDone;

  @override
  State<_AppToast> createState() => _AppToastState();
}

class _AppToastState extends State<_AppToast> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(Duration(seconds: widget.error ? 3 : 2), () {
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.error ? const Color(0xFFFFB4AE) : const Color(0xFF8FE8BA);
    final base = widget.error ? const Color(0xFF8E2A25) : const Color(0xFF1B2635);
    return Container(
      key: const Key('app_toast'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [base, Color.lerp(base, Colors.black, 0.28)!],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
        boxShadow: const [
          BoxShadow(color: Color(0x3D0E1B2C), blurRadius: 18, offset: Offset(0, 8)),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(color: accent.withValues(alpha: 0.18), shape: BoxShape.circle),
            child: Icon(
              widget.error ? Icons.error_outline_rounded : Icons.check_rounded,
              color: accent,
              size: 17,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              widget.message,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700, height: 1.3, decoration: TextDecoration.none),
            ),
          ),
        ],
      ),
    );
  }
}

Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmLabel,
  String cancelLabel = 'Vazgeç',
  bool danger = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      return Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: AppText.sheetTitle),
              const SizedBox(height: 10),
              Text(body, style: AppText.body.copyWith(color: AppColors.textSecondary)),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: SoftButton(label: cancelLabel, variant: SoftButtonVariant.secondary, onPressed: () => Navigator.of(ctx).pop(false)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SoftButton(
                      label: confirmLabel,
                      variant: danger ? SoftButtonVariant.danger : SoftButtonVariant.primary,
                      onPressed: () => Navigator.of(ctx).pop(true),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
  return result ?? false;
}

Future<void> showMessageDialog(BuildContext context, {required String title, required String body}) async {
  await showDialog<void>(
    context: context,
    builder: (ctx) {
      return Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: AppText.sheetTitle),
              const SizedBox(height: 10),
              Text(body, style: AppText.body.copyWith(color: AppColors.textSecondary)),
              const SizedBox(height: 22),
              SoftButton(label: 'Tamam', onPressed: () => Navigator.of(ctx).pop(), expand: true),
            ],
          ),
        ),
      );
    },
  );
}

/// Kart içi ayırıcı çizgi.
class SoftRowDivider extends StatelessWidget {
  const SoftRowDivider({super.key, this.height = 1, this.vertical = 14});
  final double height;
  final double vertical;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: vertical),
      child: Container(height: height, color: AppColors.divider),
    );
  }
}

/// Sol tarafta etiket, sağ tarafta değer içeren kompakt satır.
class ValueRow extends StatelessWidget {
  const ValueRow({super.key, required this.label, required this.value, this.valueColor, this.bold = false, this.subtitle});

  final String label;
  final String value;
  final Color? valueColor;
  final bool bold;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: bold ? AppText.bodyStrong : AppText.body),
                if (subtitle != null) Text(subtitle!, style: AppText.small),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                value,
                maxLines: 1,
                style: bold
                    ? AppText.numberSmall.copyWith(color: valueColor ?? AppColors.text)
                    : AppText.bodyStrong.copyWith(color: valueColor ?? AppColors.text),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
