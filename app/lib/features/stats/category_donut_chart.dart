import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/theme.dart';

@immutable
class CategoryDonutSlice {
  const CategoryDonutSlice({
    required this.name,
    required this.ratio,
    required this.color,
    this.isSelected = false,
  });

  final String name;
  final double ratio; // 0.0..1.0
  final Color color;
  final bool isSelected;
}

class _DonutArcGeometry {
  const _DonutArcGeometry({
    required this.index,
    required this.startAngle,
    required this.sweep,
  });

  final int index;
  final double startAngle;
  final double sweep;
}

/// Interactive donut chart shared by `04 统计报表` (level-1 categories) and
/// `04B 二级分类统计` (level-2 subcategories).
///
/// Uses a single arc-geometry helper for both painting and polar hit-testing so
/// tapping any ring segment maps accurately to the corresponding slice.
class CategoryDonutChart extends StatelessWidget {
  const CategoryDonutChart({
    super.key,
    required this.slices,
    required this.centerLabel,
    required this.centerValue,
    this.centerValueKey,
    this.height = 214,
    this.hasSelection = false,
    this.onSliceTap,
  });

  final List<CategoryDonutSlice> slices;
  final String centerLabel;
  final String centerValue;
  final Key? centerValueKey;
  final double height;
  final bool hasSelection;
  final ValueChanged<int>? onSliceTap;

  static const double _defaultStrokeWidth = 20.0;
  static const double _compactStrokeWidth = 17.0;
  static const double _selectedExtraWidth = 4.0;
  static const double _segmentGap = 0.03;

  static double _strokeWidthFor(Size size) =>
      size.height < 200 ? _compactStrokeWidth : _defaultStrokeWidth;

  static double _computeRadius(Size size) {
    final inset = size.height < 200 ? 28.0 : 36.0;
    return math
        .min(size.width * 0.28, size.height / 2 - inset)
        .clamp(52.0, 68.0);
  }

  static List<_DonutArcGeometry> _computeArcs(List<CategoryDonutSlice> slices) {
    final arcs = <_DonutArcGeometry>[];
    if (slices.isEmpty) return arcs;
    var startAngle = -math.pi / 2;
    final gap = slices.length > 1 ? _segmentGap : 0.0;
    for (var i = 0; i < slices.length; i++) {
      final rawSweep = slices[i].ratio * 2 * math.pi;
      final sweep = rawSweep - gap;
      if (sweep > 0) {
        arcs.add(
          _DonutArcGeometry(index: i, startAngle: startAngle, sweep: sweep),
        );
      }
      startAngle += math.max(0.0, sweep) + gap;
    }
    return arcs;
  }

  int? _hitTestSlice(Offset localPos, Size size) {
    if (slices.isEmpty) return null;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = _computeRadius(size);
    final strokeWidth = _strokeWidthFor(size);
    final dx = localPos.dx - center.dx;
    final dy = localPos.dy - center.dy;
    final distance = math.sqrt(dx * dx + dy * dy);
    // Generous touch halo around the ring stroke while ignoring the center hole.
    if (distance < radius - strokeWidth / 2 - 8 ||
        distance > radius + strokeWidth / 2 + 12) {
      return null;
    }

    // Normalize angle to [-pi/2, 3*pi/2) to match startAngle = -pi/2.
    var angle = math.atan2(dy, dx);
    if (angle < -math.pi / 2) {
      angle += 2 * math.pi;
    }

    for (final arc in _computeArcs(slices)) {
      if (angle >= arc.startAngle && angle <= arc.startAngle + arc.sweep) {
        return arc.index;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = Size(constraints.maxWidth, height);
          final radius = _computeRadius(size);
          final strokeWidth = _strokeWidthFor(size);
          final innerMaxWidth = math.max(
            48.0,
            (radius - strokeWidth / 2) * 2 - 18.0,
          );
          final chart = Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: size,
                painter: _CategoryDonutPainter(
                  slices: slices,
                  emptyColor: colors.surfaceMuted,
                  labelColor: colors.ink2,
                  hasSelection: hasSelection,
                ),
              ),
              IgnorePointer(
                child: SizedBox(
                  width: innerMaxWidth,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        centerLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: CashewTypography.caption(color: colors.ink3),
                      ),
                      const SizedBox(height: 2),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          centerValue,
                          key: centerValueKey,
                          style: CashewTypography.cardAmount(color: colors.ink)
                              .copyWith(fontSize: height < 200 ? 18 : null),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );

          if (onSliceTap == null || slices.isEmpty) return chart;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (details) {
              final hit = _hitTestSlice(details.localPosition, size);
              if (hit != null) onSliceTap!(hit);
            },
            child: chart,
          );
        },
      ),
    );
  }
}

class _CategoryDonutPainter extends CustomPainter {
  _CategoryDonutPainter({
    required this.slices,
    required this.emptyColor,
    required this.labelColor,
    required this.hasSelection,
  });

  final List<CategoryDonutSlice> slices;
  final Color emptyColor;
  final Color labelColor;
  final bool hasSelection;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = CategoryDonutChart._computeRadius(size);
    final baseStroke = CategoryDonutChart._strokeWidthFor(size);
    final rect = Rect.fromCircle(center: center, radius: radius);

    if (slices.isEmpty) {
      final paint = Paint()
        ..color = emptyColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = baseStroke;
      canvas.drawCircle(center, radius, paint);
      return;
    }

    final arcs = CategoryDonutChart._computeArcs(slices);
    final labelPlacements = <({double angle, String text, bool dimmed})>[];

    for (final arc in arcs) {
      final slice = slices[arc.index];
      final dimmed = hasSelection && !slice.isSelected;
      final stroke = slice.isSelected
          ? baseStroke + CategoryDonutChart._selectedExtraWidth
          : baseStroke;
      final paint = Paint()
        ..color = dimmed ? slice.color.withValues(alpha: 0.30) : slice.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(rect, arc.startAngle, arc.sweep, false, paint);

      // Show outer percentage callouts for up to 5 largest segments (>= 4% or top 4) matching Figma 04
      if (arc.index < 5 && (slice.ratio >= 0.04 || arc.index < 4)) {
        final midAngle = arc.startAngle + arc.sweep / 2;
        final pct = (slice.ratio * 100).round();
        final chars = slice.name.characters;
        final shortName = chars.length > 4
            ? '${chars.take(4)}…'
            : slice.name;
        labelPlacements.add((
          angle: midAngle,
          text: '$shortName $pct%',
          dimmed: dimmed,
        ));
      }
    }

    // Paint outer callout labels radially outside the ring with vertical de-overlap
    final outerRadius = radius + baseStroke / 2 + (hasSelection ? 14.0 : 12.0);
    final usedRects = <Rect>[];
    for (final lp in labelPlacements) {
      final tp = TextPainter(
        text: TextSpan(
          text: lp.text,
          style: CashewTypography.cjk(
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
            color: lp.dimmed ? labelColor.withValues(alpha: 0.45) : labelColor,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 96);

      final cosA = math.cos(lp.angle);
      final sinA = math.sin(lp.angle);
      final anchorX = center.dx + outerRadius * cosA;
      final anchorY = center.dy + outerRadius * sinA;

      double dx;
      if (cosA.abs() < 0.28) {
        dx = anchorX - tp.width / 2;
      } else if (cosA > 0) {
        dx = anchorX + 2;
      } else {
        dx = anchorX - tp.width - 2;
      }
      var dy = anchorY - tp.height / 2;
      if (sinA > 0.72) dy += 4;
      if (sinA < -0.72) dy -= 4;

      dx = dx.clamp(2.0, math.max(2.0, size.width - tp.width - 2.0));
      dy = dy.clamp(2.0, math.max(2.0, size.height - tp.height - 2.0));

      var candidate = Rect.fromLTWH(dx, dy, tp.width, tp.height);
      for (var tries = 0; tries < 4; tries++) {
        final overlap = usedRects.any((r) => r.inflate(2).overlaps(candidate));
        if (!overlap) break;
        final nudge = sinA >= 0 ? tp.height + 3 : -(tp.height + 3);
        dy = (dy + nudge).clamp(
          2.0,
          math.max(2.0, size.height - tp.height - 2.0),
        );
        candidate = Rect.fromLTWH(dx, dy, tp.width, tp.height);
      }
      usedRects.add(candidate);
      tp.paint(canvas, Offset(candidate.left, candidate.top));
    }
  }

  @override
  bool shouldRepaint(covariant _CategoryDonutPainter oldDelegate) =>
      oldDelegate.slices != slices ||
      oldDelegate.emptyColor != emptyColor ||
      oldDelegate.labelColor != labelColor ||
      oldDelegate.hasSelection != hasSelection;
}
