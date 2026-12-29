import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'soft_widgets.dart';

class BarPoint {
  const BarPoint({required this.label, required this.incomeKurus, required this.expenseKurus});
  final String label;
  final int incomeKurus;
  final int expenseKurus;
}

class PairedBarChart extends StatelessWidget {
  const PairedBarChart({super.key, required this.points, this.height = 150, this.showLabels = true});

  final List<BarPoint> points;
  final double height;
  final bool showLabels;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _PairedBarPainter(points: points, showLabels: showLabels)),
    );
  }
}

class _PairedBarPainter extends CustomPainter {
  _PairedBarPainter({required this.points, required this.showLabels});
  final List<BarPoint> points;
  final bool showLabels;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty || size.width <= 0 || size.height <= 0) return;
    final labelHeight = showLabels ? 22.0 : 0.0;
    final top = 8.0;
    final chartHeight = size.height - labelHeight - top;
    if (chartHeight <= 0) return;

    var maxValue = 0;
    for (final p in points) {
      maxValue = math.max(maxValue, math.max(p.incomeKurus, p.expenseKurus));
    }
    final divisor = maxValue <= 0 ? 1 : maxValue;

    final groupWidth = size.width / points.length;
    final barWidth = math.min(11.0, groupWidth * 0.22);
    final gap = math.min(5.0, groupWidth * 0.08);
    final pairWidth = barWidth * 2 + gap;
    final incomePaint = Paint()..color = AppColors.primary;
    final expensePaint = Paint()..color = AppColors.chartGrey;

    for (var i = 0; i < points.length; i++) {
      final p = points[i];
      final center = groupWidth * (i + 0.5);
      final left = center - pairWidth / 2;
      _bar(canvas, Rect.fromLTWH(left, top + chartHeight - _h(p.incomeKurus, divisor, chartHeight), barWidth, _h(p.incomeKurus, divisor, chartHeight)), incomePaint);
      _bar(
        canvas,
        Rect.fromLTWH(left + barWidth + gap, top + chartHeight - _h(p.expenseKurus, divisor, chartHeight), barWidth, _h(p.expenseKurus, divisor, chartHeight)),
        expensePaint,
      );

      if (showLabels) {
        final tp = TextPainter(
          text: TextSpan(
            text: p.label,
            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: AppColors.textMuted, height: 1.0),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
          ellipsis: '…',
        )..layout(maxWidth: groupWidth - 2);
        tp.paint(canvas, Offset(center - tp.width / 2, size.height - tp.height - 1));
      }
    }
  }

  double _h(int value, int divisor, double chartHeight) {
    if (value <= 0) return 3;
    return math.max(3, value / divisor * chartHeight);
  }

  void _bar(Canvas canvas, Rect rect, Paint paint) {
    final r = RRect.fromRectAndCorners(
      rect,
      topLeft: const Radius.circular(5),
      topRight: const Radius.circular(5),
      bottomLeft: const Radius.circular(2),
      bottomRight: const Radius.circular(2),
    );
    canvas.drawRRect(r, paint);
  }

  @override
  bool shouldRepaint(covariant _PairedBarPainter oldDelegate) {
    if (oldDelegate.showLabels != showLabels || oldDelegate.points.length != points.length) return true;
    for (var i = 0; i < points.length; i++) {
      final a = oldDelegate.points[i];
      final b = points[i];
      if (a.label != b.label || a.incomeKurus != b.incomeKurus || a.expenseKurus != b.expenseKurus) return true;
    }
    return false;
  }
}

class ChartLegend extends StatelessWidget {
  const ChartLegend({super.key, this.incomeLabel = 'Gelir', this.expenseLabel = 'Gider'});
  final String incomeLabel;
  final String expenseLabel;

  @override
  Widget build(BuildContext context) {
    Widget item(Color color, String label) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
            const SizedBox(width: 6),
            Text(label, style: AppText.small),
          ],
        );
    return Wrap(
      spacing: 16,
      runSpacing: 6,
      children: [item(AppColors.primary, incomeLabel), item(AppColors.chartGrey, expenseLabel)],
    );
  }
}

class KpiItem {
  const KpiItem({required this.label, required this.value, this.color});
  final String label;
  final String value;
  final Color? color;
}

/// Referans tasarımdaki üç sütunlu gelir / gider / net kâr kartı.
class KpiTrio extends StatelessWidget {
  const KpiTrio({super.key, required this.items, this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 18)});

  final List<KpiItem> items;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) Container(width: 1, height: 40, color: AppColors.divider, margin: const EdgeInsets.symmetric(horizontal: 4)),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(items[i].label, style: AppText.label, textAlign: TextAlign.center),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      items[i].value,
                      maxLines: 1,
                      style: AppText.numberCard.copyWith(color: items[i].color ?? AppColors.text),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
